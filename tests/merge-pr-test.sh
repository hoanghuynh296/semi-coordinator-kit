#!/usr/bin/env bash
# scripts/merge-pr.sh against a fake gh: refuses on closed, stale head, red, pending and no
# checks (no merge); merges with the right flags; closes linked issues off the default branch;
# records the pending Next so the Stop guard holds (Claude Code and Antigravity payloads);
# exempt heads; per-issue archive line and worktree removal; at most 6 lines; refuses a base the
# profile's "Owner approves merges into:" names unless --owner-approved; refuses without a
# Reviewer pass for the exact head (#149), with the release/* and backmerge/* rules.
set -uo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
plugin="$root/plugins/coordinator"
script="$plugin/scripts/merge-pr.sh"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
pass=0; failn=0
ok() { pass=$((pass+1)); echo "PASS $1"; }
bad() { failn=$((failn+1)); echo "FAIL $1"; [[ -n "${2:-}" ]] && printf '%s\n' "$2"; return 0; }
export GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com \
  GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com

# Fake gh. $FAKE/view: pr view JSON; $FAKE/checks: pr checks output ("ERR <text>" fails);
# pr merge appends its args to $FAKE/merge.log and marks the PR merged ($FAKE/merge-fail: fails);
# issue close appends to $FAKE/close.log; repo view prints $FAKE/default.
cat >"$tmp/gh" <<'GH'
#!/usr/bin/env bash
F="$FAKE"
out() { local c; c="$(cat "$1")"; if [[ "$c" == ERR* ]]; then echo "${c#ERR }" >&2; exit 1; fi; printf '%s\n' "$c"; }
case "$1 $2" in
  "pr view") if [[ " $* " == *" --jq .state "* ]]; then [[ -f "$F/state-fail" ]] && { echo "timeout" >&2; exit 1; }
               [[ -f "$F/merged" ]] && echo MERGED || echo OPEN
             else out "$F/view"; fi ;;
  "pr checks") out "$F/checks" ;;
  "pr merge") echo "$*" >>"$F/merge.log"
              [[ -f "$F/merge-landed-fail" ]] && { touch "$F/merged"; echo "failed to delete branch" >&2; exit 1; }
              [[ -f "$F/merge-fail" ]] && { echo "GraphQL: Head branch was modified" >&2; exit 1; }
              touch "$F/merged" ;;
  "issue close") echo "$*" >>"$F/close.log" ;;
  "repo view") cat "$F/default" ;;
  "pr list") echo "$*" >>"$F/list.log"; if [[ -f "$F/list" ]]; then out "$F/list"; else echo "[]"; fi ;;
  "api graphql") if [[ -f "$F/tags" ]]; then out "$F/tags"; else echo '{"data":{"repository":{"refs":{"nodes":[]}}}}'; fi ;;
esac
GH
chmod +x "$tmp/gh"
export COORDINATOR_GH="$tmp/gh" COORDINATOR_HOME="$tmp/home"
unset COORDINATOR_SESSION_ID COORDINATOR_GH_LOGIN
SID=coord-sess-1
mkdir -p "$COORDINATOR_HOME/sessions"; printf 'ledger=%s\nproject=%s\n' "$tmp/ledger" "$tmp" >"$COORDINATOR_HOME/sessions/$SID"
SHA=abcdef1234567890abcdef1234567890abcdef12

# verdict <owner/repo> <n> <sha> [first line]: the record the reviewer-verdict hook writes
V="$COORDINATOR_HOME/verdicts"
verdict() {
  local r; r="$(printf '%s' "$1" | tr 'A-Z/' 'a-z_')"; r="${r/_/__}"; mkdir -p "$V"
  printf '%s\nPR: %s#%s\nHead: %s\n' "${4:-Verdict: APPROVE}" "$1" "$2" "$3" >"$V/${r}__$2__$3"
}
# case_ [head ref] [base] [state] [author] [repo]: every case starts with a pass for o/r#7 at $SHA
case_() {
  rm -rf "$tmp/f"; mkdir -p "$tmp/f"; export FAKE="$tmp/f"
  rm -rf "$COORDINATOR_HOME/state" "$V"; verdict "${5:-o/r}" 7 "$SHA"
  printf '{"state":"%s","url":"https://github.com/%s/pull/7","headRefOid":"%s","headRefName":"%s","baseRefName":"%s","author":{"login":"%s"},"closingIssuesReferences":[{"number":12,"repository":{"name":"r","owner":{"login":"o"}}}]}' \
    "${3:-OPEN}" "${5:-o/r}" "$SHA" "${1:-feat/12-x}" "${2:-develop}" "${4:-agent-bot}" >"$FAKE/view"
  echo '[{"name":"tests","bucket":"pass"},{"name":"lint","bucket":"skipping"}]' >"$FAKE/checks"
  echo main >"$FAKE/default"
}
# run <args...>: sets out, rc
run() { rc=0; out="$(bash "$script" "$@" 2>&1)" || rc=$?; }
expect() { # name rc needle
  if [[ $rc -eq $2 && "$out" == *"$3"* ]]; then ok "$1"; else bad "$1 (rc $rc, want $2, needle '$3')" "$out"; fi; }
nomerge() { [[ ! -f "$FAKE/merge.log" ]] && ok "$1: no merge" || bad "$1: merged anyway"; }
lines() { printf '%s\n' "$out" | wc -l | tr -d ' '; }

# Refusals
case_ x x MERGED; run o/r 7 abcdef1 --session $SID
expect "merged PR is refused" 1 "refused: o/r#7 is merged, not open"; nomerge "merged"
case_ x x CLOSED; run o/r 7 abcdef1 --session $SID
expect "closed PR is refused" 1 "is closed, not open"; nomerge "closed"
case_; run o/r 7 1234567 --session $SID
expect "stale head is refused" 1 "refused: stale head: o/r#7 head is abcdef1, reviewed 1234567"; nomerge "stale"
case_; echo '[{"name":"tests","bucket":"fail"},{"name":"lint","bucket":"pass"}]' >"$FAKE/checks"; run o/r 7 abcdef1 --session $SID
expect "red CI is refused" 1 "refused: CI red on abcdef1: tests"; nomerge "red"
case_; echo '[{"name":"tests","bucket":"pending"}]' >"$FAKE/checks"; run o/r 7 abcdef1 --session $SID
expect "pending CI is refused" 1 "refused: CI pending on abcdef1: tests"; nomerge "pending"
case_; echo "ERR no checks reported on the 'feat' branch" >"$FAKE/checks"; run o/r 7 abcdef1 --session $SID
expect "no checks is refused" 1 "refused: no CI checks"; nomerge "no checks"
[[ "$(lines)" == 1 ]] && ok "a refusal is one line" || bad "a refusal is one line" "$out"
case_; echo "ERR HTTP 404" >"$FAKE/view"; run o/r 7 abcdef1 --session $SID
expect "gh error exits 2" 2 "error: gh pr view: HTTP 404"; nomerge "gh error"
run o/r seven abcdef1; expect "bad args are usage" 2 "Usage"

# Merge into develop: flags, issue closed, pending recorded, Next line
case_; run o/r 7 abcdef1 --session $SID
expect "merges and reports" 0 "merge-pr: o/r#7 merged into develop (merge, abcdef1); closed o/r#12"
grep -q -- "pr merge 7 -R o/r --merge --delete-branch --match-head-commit $SHA" "$FAKE/merge.log" \
  && ok "merge uses --merge --delete-branch --match-head-commit <full sha>" || bad "merge flags" "$(cat "$FAKE/merge.log")"
grep -q -- 'issue close 12 -R o/r --comment Merged in o/r#7' "$FAKE/close.log" && ok "linked issue closed with comment" \
  || bad "linked issue closed" "$(cat "$FAKE/close.log" 2>/dev/null)"
[[ "$out" == *"send to the author: PR #7 merged. Next: done"* ]] && ok "prints the Next line" || bad "prints the Next line" "$out"
[[ "$(bash "$plugin/scripts/next-clear.sh" $SID --list)" == "o/r#7" ]] && ok "pending Next recorded in the session state" \
  || bad "pending Next recorded"
[[ "$(lines)" -le 6 ]] && ok "at most 6 lines" || bad "at most 6 lines" "$out"

# The Stop guard holds the turn on both runtimes, and the sent message clears it
o="$(printf '{"session_id":"%s","stop_hook_active":false}' $SID | bash "$plugin/hooks/next-guard.sh")"
[[ "$o" == *'"decision":"block"'*"o/r#7"* ]] && ok "Stop guard blocks (Claude Code)" || bad "Stop guard blocks (Claude Code)" "$o"
rm -f "$COORDINATOR_HOME/state/$SID/stop-blocks"
o="$(printf '{"conversationId":"%s"}' $SID | bash "$plugin/hooks/next-guard.sh")"
[[ "$o" == *'"decision":"continue"'*"o/r#7"* ]] && ok "Stop guard holds (Antigravity)" || bad "Stop guard holds (Antigravity)" "$o"
printf '{"session_id":"%s","tool_name":"SendMessage","tool_input":{"to":"a","message":"PR #7 merged. Next: done"}}' $SID \
  | bash "$plugin/hooks/next-sent.sh" >/dev/null
[[ -z "$(bash "$plugin/scripts/next-clear.sh" $SID --list)" ]] && ok "sending the printed line clears it" || bad "sending clears it"

# Non-default base, closingIssuesReferences empty: the body's closing keywords close the issues
body_case() { # body-json-string
  case_; python3 -I - "$FAKE/view" "$1" <<'PY'
import json, sys
f = sys.argv[1]; v = json.load(open(f)); v["closingIssuesReferences"] = []; v["body"] = sys.argv[2]
json.dump(v, open(f, "w"))
PY
}
body_case $'Closes #12\n\nAlso fixes o2/other#5, resolved #6 and closes #12.\nRefs #30'
run o/r 7 abcdef1 --session $SID
expect "body keywords close issues when closingIssuesReferences is empty" 0 "closed o/r#12, o2/other#5, o/r#6"
[[ "$(wc -l <"$FAKE/close.log" | tr -d ' ')" == 3 ]] && grep -q 'issue close 5 -R o2/other --comment Merged in o/r#7' "$FAKE/close.log" \
  && ok "each issue closed once, with the comment" || bad "each once" "$(cat "$FAKE/close.log")"
body_case $'Closes #12\nFixes #13'
python3 -I - "$FAKE/view" <<'PY'
import json, sys
f = sys.argv[1]; v = json.load(open(f)); v["closingIssuesReferences"] = [{"number": 12, "repository": {"name": "r", "owner": {"login": "o"}}}]
json.dump(v, open(f, "w"))
PY
run o/r 7 abcdef1 --session $SID
[[ "$(wc -l <"$FAKE/close.log" | tr -d ' ')" == 2 && "$out" == *"closed o/r#12, o/r#13"* ]] && ok "reference and body overlap closes once" || bad "overlap" "$out $(cat "$FAKE/close.log")"
body_case $'Refs #30\nSee `Closes #31` and not `Closes` #32\n```\nCloses #33\n```\nCloses nothing here, fixed-up wording, prefixes #34'
run o/r 7 abcdef1 --session $SID
[[ ! -f "$FAKE/close.log" && "$out" != *closed* ]] && ok "Refs, code block, inline code and prose close nothing" || bad "negatives" "$out $(cat "$FAKE/close.log" 2>/dev/null)"
body_case $'Closes #12'; echo main >"$FAKE/default"; sed -i.bak 's/"baseRefName": "develop"/"baseRefName": "main"/' "$FAKE/view"
run o/r 7 abcdef1 --session $SID
[[ ! -f "$FAKE/close.log" ]] && ok "default base: the body is left to GitHub" || bad "default base body" "$out"

# Default branch base: no issue close; squash from the profile; --method wins
case_ feat/12-x main; mkdir -p "$tmp/ledger/coordination"; echo "- Integration branch: main. Merge method: squash." >"$tmp/ledger/coordination/PROFILE.md"
run o/r 7 abcdef1 --session $SID --ledger "$tmp/ledger"
expect "squash from the profile" 0 "merged into main (squash, abcdef1)"
[[ ! -f "$FAKE/close.log" && "$out" != *closed* ]] && ok "no issue close on the default branch" || bad "no issue close on the default branch" "$out"
case_; run o/r 7 abcdef1 --session $SID --ledger "$tmp/ledger" --method rebase
expect "--method wins over the profile" 0 "(rebase, abcdef1)"

# Merge failure
case_; touch "$FAKE/merge-fail"; run o/r 7 abcdef1 --session $SID
expect "failed merge exits 3" 3 "merge failed: o/r#7 is OPEN: GraphQL: Head branch was modified"
[[ -z "$(bash "$plugin/scripts/next-clear.sh" $SID --list)" ]] && ok "failed merge records nothing" || bad "failed merge records nothing"

# Exempt heads and login
mkdir -p "$tmp/rel/coordination"; echo "- Integration branch: \`develop\`. Release branch: main." >"$tmp/rel/coordination/PROFILE.md"
SHA2=2222222222222222222222222222222222222222
for h in release/v1.2.0 backmerge/main coordinator/ledger; do
  case_ "$h"; echo '[{"number":5,"headRefOid":"'$SHA2'","headRefName":"feat/5-y"}]' >"$FAKE/list"; verdict o/r 5 $SHA2
  run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
  if [[ $rc -eq 0 && "$out" == *"no Next message: exempt head $h"* && -z "$(bash "$plugin/scripts/next-clear.sh" $SID --list)" ]]; then
    ok "exempt head $h: no pending Next"; else bad "exempt head $h" "$out"; fi
done
case_ feat/x develop OPEN owner-me; COORDINATOR_GH_LOGIN=owner-me run o/r 7 abcdef1 --session $SID
expect "PR by COORDINATOR_GH_LOGIN is exempt" 0 "no Next message"

# Reviewer verdict (#149): a pass recorded for this exact head, else no merge
case_; rm -rf "$V"; run o/r 7 abcdef1 --session $SID
expect "no record is refused" 1 "refused: no Reviewer pass recorded for o/r#7 at abcdef1"; nomerge "no record"
[[ "$(lines)" == 1 ]] && ok "the verdict refusal is one line" || bad "the verdict refusal is one line" "$out"
case_; verdict o/r 7 "$SHA" "Verdict: CHANGES REQUIRED"; run o/r 7 abcdef1 --session $SID
expect "a failing record is refused" 1 "no Reviewer pass recorded"; nomerge "failing record"
case_; rm -rf "$V"; verdict o/r 7 1111111111111111111111111111111111111111; run o/r 7 abcdef1 --session $SID
expect "a record for an old head is refused" 1 "no Reviewer pass recorded for o/r#7 at abcdef1"; nomerge "old head"
case_; printf 'Verdict: APPROVE\nHead: 1111111111111111111111111111111111111111\n' >"$V/o__r__7__$SHA"; run o/r 7 abcdef1 --session $SID
expect "a record whose Head line is another sha is refused" 1 "no Reviewer pass"; nomerge "Head line mismatch"
case_; verdict o/r 8 "$SHA"; rm -f "$V/o__r__7__$SHA"; run o/r 7 abcdef1 --session $SID
expect "a pass for another PR number does not count" 1 "no Reviewer pass"; nomerge "other PR"
if [[ "$(id -u)" != 0 ]]; then
  case_; chmod 000 "$V/o__r__7__$SHA"; run o/r 7 abcdef1 --session $SID; chmod 600 "$V/o__r__7__$SHA"
  expect "an unreadable record is refused" 1 "refused: cannot read the Reviewer record for o/r#7"; nomerge "unreadable"
fi
case_; rm -rf "$V"; mkdir -p "$tmp/ledger/coordination"; echo "- Owner approves merges into: develop." >"$tmp/ledger/coordination/PROFILE.md"
run o/r 7 abcdef1 --session $SID --ledger "$tmp/ledger" --owner-approved
expect "--owner-approved does not replace a verdict" 1 "no Reviewer pass recorded"; nomerge "owner-approved without verdict"
run o/r 7 abcdef1 --session $SID --ledger "$tmp/ledger"
expect "the owner refusal still comes first" 1 "need the owner's approval"
case_; rm -rf "$V"; echo '[{"name":"tests","bucket":"fail"}]' >"$FAKE/checks"; run o/r 7 abcdef1 --session $SID
expect "existing refusals are still reported without a record" 1 "refused: CI red"
case_ coordinator/ledger; rm -rf "$V"; run o/r 7 abcdef1 --session $SID
expect "coordinator/* needs a verdict" 1 "no Reviewer pass recorded"; nomerge "coordinator head"
case_ backmerge/v1.2.0; rm -rf "$V"; run o/r 7 abcdef1 --session $SID
expect "backmerge/* needs no verdict" 0 "no Next message: exempt head backmerge/v1.2.0"

# release/*: every PR merged into the integration branch since the last tag has a pass
SHA3=3333333333333333333333333333333333333333
rel() { # [tags json]: a release PR, PRs 5 (reviewed), 6 (backmerge) merged into develop
  case_ release/v1.3.0 main; rm -rf "$V"; verdict o/r 5 $SHA2
  echo '[{"number":5,"headRefOid":"'$SHA2'","headRefName":"feat/5-y"},{"number":6,"headRefOid":"'$SHA3'","headRefName":"backmerge/v1.2.0"}]' >"$FAKE/list"
  [[ -n "${1:-}" ]] && printf '%s' "$1" >"$FAKE/tags"; return 0
}
TAGS='{"data":{"repository":{"refs":{"nodes":[{"name":"v1.2.0","target":{"committedDate":"2026-11-01T10:00:00Z"}}]}}}}'
rel "$TAGS"; run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "release: every PR since the tag reviewed merges" 0 "merged into main"
grep -q -- '--base develop --state merged --limit 300 --json number,headRefOid,headRefName --search merged:>=2026-11-01T10:00:00Z' "$FAKE/list.log" \
  && ok "release: lists the PRs merged into the integration branch since the tag" || bad "release list args" "$(cat "$FAKE/list.log")"
rel '{"data":{"repository":{"refs":{"nodes":[{"name":"v1.2.0","target":{"target":{"committedDate":"2026-11-02T10:00:00Z"}}}]}}}}'
run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "release: an annotated tag's commit date" 0 "merged into main"
grep -q -- 'merged:>=2026-11-02T10:00:00Z' "$FAKE/list.log" && ok "release: annotated tag date used" || bad "annotated tag date" "$(cat "$FAKE/list.log")"
rel "$TAGS"; echo '[{"number":5,"headRefOid":"'$SHA2'","headRefName":"feat/5-y"},{"number":9,"headRefOid":"'$SHA3'","headRefName":"feat/9-z"}]' >"$FAKE/list"
run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "release with one unreviewed PR is refused" 1 "refused: PRs merged into develop since v1.2.0 without a readable Reviewer pass: #9"; nomerge "release unreviewed"
rel "$TAGS"; echo '[{"number":5,"headRefOid":"'$SHA3'","headRefName":"feat/5-y"}]' >"$FAKE/list"
run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "release: a pass for another head of the PR does not count" 1 "without a readable Reviewer pass: #5"; nomerge "release old head"
rel; run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "release with no tag yet checks every PR merged into the branch" 0 "merged into main"
[[ "$(cat "$FAKE/list.log")" != *--search* ]] && ok "release with no tag: no date filter" || bad "no tag: no date filter" "$(cat "$FAKE/list.log")"
rel; echo '[{"number":9,"headRefOid":"'$SHA3'","headRefName":"feat/9-z"}]' >"$FAKE/list"; run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "release with no tag and an unreviewed PR is refused" 1 "into develop (no tag yet) without a readable Reviewer pass: #9"; nomerge "no tag unreviewed"
rel "$TAGS"; echo "ERR HTTP 502" >"$FAKE/list"; run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "release: an unreadable PR list is refused" 1 "refused: cannot read the PRs merged into develop: HTTP 502"; nomerge "list error"
rel "ERR GraphQL: rate limited"; run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "release: an unreadable tag is refused" 1 "refused: cannot read the last tag of o/r: GraphQL: rate limited"; nomerge "tag error"
rel "$TAGS"; python3 -I -c 'import json; print(json.dumps([{"number": i, "headRefOid": "2"*40, "headRefName": "f"} for i in range(300)]))' >"$FAKE/list"
run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "release: a list cut off by the limit is refused" 1 "the list is cut off"; nomerge "cut off"
rel "$TAGS"; echo '[]' >"$FAKE/list"; run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "release: an empty list is refused" 1 "no PR merged into develop since v1.2.0"; nomerge "empty list"
rel "$TAGS"; run o/r 7 abcdef1 --session $SID
expect "release without the profile is refused" 1 "needs --ledger with the profile's Integration branch"; nomerge "release no profile"
mkdir -p "$tmp/rel2/coordination"; echo "- Integration branch: \`<develop>\`." >"$tmp/rel2/coordination/PROFILE.md"
rel "$TAGS"; run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel2"
expect "release with a placeholder Integration branch is refused" 1 "needs --ledger with the profile's Integration branch"
mkdir -p "$tmp/rel3/coordination"; echo "- **Integration branch:** main. Merge method: merge." >"$tmp/rel3/coordination/PROFILE.md"
rel "$TAGS"; run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel3"
expect "tag-only repo: the base is the integration branch" 0 "merged into main"
grep -q -- '--base main ' "$FAKE/list.log" && ok "tag-only repo lists the PRs merged into the base" || bad "tag-only base" "$(cat "$FAKE/list.log")"

# Session: missing or unregistered → warning, merge still reported
case_; run o/r 7 abcdef1
expect "no session warns" 0 "WARNING: no --session"
case_; COORDINATOR_SESSION_ID=$SID run o/r 7 abcdef1
expect "session from COORDINATOR_SESSION_ID" 0 "pending Next recorded for $SID"
case_; run o/r 7 abcdef1 --session nobody
expect "unregistered session warns" 0 "WARNING: nobody is not a registered coordinator"

# Same number pending in another repo → the line names the repo
case_; bash "$plugin/scripts/next-clear.sh" $SID --add other/repo#7 >/dev/null; run o/r 7 abcdef1 --session $SID
expect "same number in two repos names the repo" 0 "PR o/r#7 merged. Next: done"

# Per-issue author: archive line, worktree removed; same session: neither
mkdir -p "$tmp/g"; git init -q --bare "$tmp/g/origin.git"
git clone -q "$tmp/g/origin.git" "$tmp/g/repo" 2>/dev/null
git -C "$tmp/g/repo" commit -q --allow-empty -m init && git -C "$tmp/g/repo" push -q origin HEAD:main 2>/dev/null
git -C "$tmp/g/repo" worktree add -q -b feat/12-x "$tmp/g/repo/.claude/worktrees/agent-12" 2>/dev/null
git -C "$tmp/g/repo/.claude/worktrees/agent-12" commit -q --allow-empty -m work
git -C "$tmp/g/repo/.claude/worktrees/agent-12" push -q origin feat/12-x 2>/dev/null
case_; run o/r 7 abcdef1 --session $SID --per-issue "Agent: core #12" --repo-dir "$tmp/g/repo" --next "#13 (same session)"
expect "same session: no archive" 0 "PR #7 merged. Next: #13 (same session)"
[[ "$out" != *archive:* && -d "$tmp/g/repo/.claude/worktrees/agent-12" ]] && ok "same session keeps session and worktree" || bad "same session keeps session and worktree" "$out"
echo dirty >"$tmp/g/repo/.claude/worktrees/agent-12/scratch.txt"
case_; run o/r 7 abcdef1 --session $SID --per-issue "Agent: core #12" --repo-dir "$tmp/g/repo"
expect "dirty worktree is kept" 0 "worktree: kept:"
rm "$tmp/g/repo/.claude/worktrees/agent-12/scratch.txt"
case_; run o/r 7 abcdef1 --session $SID --per-issue "Agent: core #12" --repo-dir "$tmp/g/repo"
expect "per-issue: archive line" 0 "archive: Agent: core #12"
[[ -n "${SHOW:-}" ]] && printf '%s\n' "$out"
[[ "$out" == *"send to Agent: core #12: PR #7 merged. Next: done"* ]] && ok "Next line names the author" || bad "Next line names the author" "$out"
[[ "$out" == *"worktree: removed"* && ! -d "$tmp/g/repo/.claude/worktrees/agent-12" ]] && ok "clean pushed worktree removed" || bad "clean pushed worktree removed" "$out"
[[ "$(lines)" -le 6 ]] && ok "per-issue output is at most 6 lines" || bad "per-issue output is at most 6 lines" "$out"
case_; run o/r 7 abcdef1 --session $SID --per-issue "Agent: core #12" --repo-dir "$tmp/g/repo"
expect "no worktree left" 0 "worktree: none for feat/12-x"

# The merge call fails but the PR merged (branch delete failed): merged, noted, Next recorded
case_; touch "$FAKE/merge-landed-fail"; run o/r 7 abcdef1 --session $SID
expect "nonzero gh pr merge on a MERGED PR counts as merged" 0 "merged into develop (merge, abcdef1); gh pr merge exited 1 (failed to delete branch; check the branch was deleted); closed o/r#12"
[[ "$(bash "$plugin/scripts/next-clear.sh" $SID --list)" == "o/r#7" ]] && ok "landed merge records the pending Next" || bad "landed merge records the pending Next" "$out"
# The state lookup fails: unknown, Next recorded anyway, exit 4
case_; touch "$FAKE/state-fail"; run o/r 7 abcdef1 --session $SID
expect "state lookup fails -> state unknown" 4 "merge state unknown (gh pr merge exit 0): check it and send the Next anyway"
[[ "$out" == *"PR #7 merged. Next: done"* && "$(bash "$plugin/scripts/next-clear.sh" $SID --list)" == "o/r#7" ]] \
  && ok "unknown state still records the pending Next and prints the line" || bad "unknown state records the pending Next" "$out"
[[ ! -f "$FAKE/close.log" ]] && ok "unknown state closes no issue" || bad "unknown state closes no issue"

# Merge method: only the value after the colon; a placeholder is unset
for pv in 'Merge method: <merge commit or squash>.:merge' 'Merge method: merge (never squash).:merge' \
          'Merge method: Squash.:squash' 'Merge method: rebase:rebase' \
          'Merge method: `squash`.:squash' 'Merge method: "squash":squash' "Merge method: 'rebase'.:rebase" \
          'Merge method: **squash**:squash' 'Merge method: `<merge commit or squash>`.:merge' \
          '- **Merge method:** squash:squash' '**Merge method:** `rebase`.:rebase'; do
  case_; printf -- '- Integration branch: develop. %s\n' "${pv%:*}" >"$tmp/ledger/coordination/PROFILE.md"
  run o/r 7 abcdef1 --session $SID --ledger "$tmp/ledger"
  expect "profile '${pv%:*}' -> ${pv##*:}" 0 "(${pv##*:}, abcdef1)"
done

# Owner approves merges into: a named base refuses without --owner-approved; none, a
# placeholder or no line lets the coordinator merge (the kit default)
for pv in 'Owner approves merges into: none.:0' 'Owner approves merges into: <none | branch>.:0' \
          'Owner approves merges into: `none` (the coordinator merges).:0' 'Merge method: merge.:0' \
          'Owner approves merges into: develop.:1' 'Owner approves merges into: `main`, `develop`.:1' \
          '**Owner approves merges into:** develop:1' 'Owner approves merges into: main.:0'; do
  case_; printf -- '- Integration branch: develop. %s\n' "${pv%:*}" >"$tmp/ledger/coordination/PROFILE.md"
  run o/r 7 abcdef1 --session $SID --ledger "$tmp/ledger"
  if [[ "${pv##*:}" == 1 ]]; then
    expect "profile '${pv%:*}' refuses develop" 1 "merges into develop need the owner's approval"; nomerge "owner-approved base"
    run o/r 7 abcdef1 --session $SID --ledger "$tmp/ledger" --owner-approved
    expect "profile '${pv%:*}' + --owner-approved merges" 0 "merged into develop"
  else
    expect "profile '${pv%:*}' lets the coordinator merge develop" 0 "merged into develop"
  fi
done

# An unregistered session leaves no state dir behind
case_; run o/r 7 abcdef1 --session typo-sess
[[ ! -e "$COORDINATOR_HOME/state/typo-sess" ]] && ok "unregistered session creates no state dir" || bad "unregistered session creates no state dir"

# The key merge-reminder stores comes from the PR URL; a case-different one is the same PR
case_ feat/12-x develop OPEN agent-bot Owner/Repo
bash "$plugin/scripts/next-clear.sh" $SID --add Owner/Repo#7 >/dev/null
run owner/repo 7 abcdef1 --session $SID
[[ "$(bash "$plugin/scripts/next-clear.sh" $SID --list)" == "Owner/Repo#7" && "$out" == *"PR #7 merged."* ]] \
  && ok "case-different repo arg resolves to the URL key, no duplicate" || bad "case-different key" "$(bash "$plugin/scripts/next-clear.sh" $SID --list; echo "$out")"
printf '{"session_id":"%s","tool_name":"SendMessage","tool_input":{"to":"a","message":"PR owner/repo#7 merged. Next: done"}}' $SID \
  | bash "$plugin/hooks/next-sent.sh" >/dev/null
[[ -z "$(bash "$plugin/scripts/next-clear.sh" $SID --list)" ]] && ok "a lower-case owner/repo#N message clears the URL key" || bad "lower-case message clears the URL key"

echo "passed $pass, failed $failn"
[[ $failn -eq 0 ]]
