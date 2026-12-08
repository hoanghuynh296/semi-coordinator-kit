#!/usr/bin/env bash
# scripts/merge-pr.sh against a fake gh: refuses on closed, stale head, red, pending and no
# checks (no merge); merges with the right flags; closes linked issues off the default branch;
# records the pending Next so the Stop guard holds (Claude Code and Antigravity payloads);
# exempt heads; per-issue archive line and worktree removal; at most 6 lines; refuses a base the
# profile's "Owner approves merges into:" names unless --owner-approved; refuses without a
# Reviewer pass for the exact head (#149), with the release/* and backmerge/* rules; merges without
# checks only for a repo on the profile's "Repos without PR CI:" line with no run for the head (#164);
# the exemptions use the profile's "Release branch:" (#165).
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
# issue close appends to $FAKE/close.log (fails for a number listed in $FAKE/close-fail);
# repo view prints $FAKE/default; api calls are logged to $FAKE/api.log (graphql: graphql.log).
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
  "issue close") echo "$*" >>"$F/close.log"; [[ -f "$F/close-fail" ]] && grep -qx "$3" "$F/close-fail" && exit 1; true ;;
  "repo view") cat "$F/default" ;;
  "pr list") echo "$*" >>"$F/list.log"; if [[ -f "$F/list" ]]; then out "$F/list"; else echo "[]"; fi ;;
  "api graphql") echo "$*" >>"$F/graphql.log"; out "$F/graphql" ;;
  "api "*) echo "$*" >>"$F/api.log"; f="$F/api/$(printf '%s' "$2" | tr '/.?=' '____')"; if [[ -f "$f" ]]; then out "$f"; else echo "HTTP 404" >&2; exit 1; fi ;;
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
body_case $'Closes #12\n\nAlso fixes:\n- Fixes o2/other#5, resolved #6 and closes #12.\nRefs #30'
run o/r 7 abcdef1 --session $SID
expect "body keywords close issues when closingIssuesReferences is empty" 0 "closed o/r#12, o2/other#5, o/r#6"
[[ "$(wc -l <"$FAKE/close.log" | tr -d ' ')" == 3 ]] && grep -q 'issue close 5 -R o2/other --comment Merged in o/r#7' "$FAKE/close.log" \
  && ok "each issue closed once, with the comment" || bad "each once" "$(cat "$FAKE/close.log")"
[[ "$out" != *"not closed"* ]] && ok "no unsure note when every ref is counted" || bad "no unsure note" "$out"
# Line-start rule (#167). closes <name> <body> <closed needle>: exactly those close, no note
closes() {
  body_case "$2"; run o/r 7 abcdef1 --session $SID
  [[ $rc -eq 0 && "$out" == *"; closed $3"* && "$out" != *"; closed $3,"* && "$out" != *"not closed"* ]] && ok "$1" || bad "$1" "$out"
}
closes "Closes #12 closes" 'Closes #12' "o/r#12"
closes "list item with two refs closes both" $'- Fixes #12, #13' "o/r#12, o/r#13"
closes "keyword joined by and closes both" 'Closes #12 and fixes #13' "o/r#12, o/r#13"
closes "colon, owner/repo ref and CRLF close" $'Closes: #12\r\n- Fixes o/r#13' "o/r#12, o/r#13"
closes "numbered item, 3 spaces, ', and' close" $'   1. Resolves #12, and o2/x#4' "o/r#12, o2/x#4"
closes "a <!-- in inline code opens no comment" $'Use `<!--` here\nCloses #12' "o/r#12"
closes "a <!-- in a fence opens no comment" $'```\n<!--\n```\nCloses #12' "o/r#12"
# nothing <name> <body> [note needle]: no close at all; the note is exactly the needle, or absent
nothing() {
  body_case "$2"; run o/r 7 abcdef1 --session $SID
  if [[ $rc -ne 0 || -f "$FAKE/close.log" || "$out" == *"; closed "* ]]; then bad "$1: closed" "$out"
  elif [[ -n "${3:-}" && "$out" != *"; not closed (unsure): $3"$'\n'* ]]; then bad "$1: note" "$out"
  elif [[ -z "${3:-}" && "$out" == *"not closed"* ]]; then bad "$1: unexpected note" "$out"
  else ok "$1"; fi
}
nothing "the issue's sentence closes nothing and is named" 'Part of #12. Only the later part closes #12.' "o/r#12"
nothing "a keyword after inline code closes nothing" '`x` closes #12' "o/r#12"
nothing "a 4-space line closes nothing and is named" '    Closes #12' "o/r#12"
nothing "a block quote closes nothing and is named" '> Closes #12' "o/r#12"
nothing "a keyword in a multi-line HTML comment closes nothing, unnamed" $'<!--\nCloses #12\n-->'
nothing "an unclosed comment runs to the end" $'<!-- draft\nCloses #12\nFixes #13'
nothing "a keyword without a ref right after closes and names nothing" 'This closes the gap in #12'
body_case $'Closes #12 #13'; run o/r 7 abcdef1 --session $SID
[[ "$out" == *"; closed o/r#12; not closed (unsure): o/r#13"$'\n'* && "$(wc -l <"$FAKE/close.log" | tr -d ' ')" == 1 ]] \
  && ok "a ref with no joiner is unsure: named, not closed" || bad "no joiner" "$out"
body_case $'Closes #12\nPart of it also fixes #12 and fixes #13'; run o/r 7 abcdef1 --session $SID
[[ "$out" == *"; closed o/r#12; not closed (unsure): o/r#13"$'\n'* ]] && ok "a ref closed on its own line is not named" || bad "closed not named" "$out"
body_case $'Closes #12\nThat fixes #12'; echo 12 >"$FAKE/close-fail"; run o/r 7 abcdef1 --session $SID
[[ "$out" == *"; could not close o/r#12"$'\n'* && "$out" != *"not closed"* ]] && ok "a ref that could not close is not named" || bad "could not close" "$out"
body_case 'Part of #12. Only the later part closes #12.'; sed -i.bak 's/"baseRefName": "develop"/"baseRefName": "main"/' "$FAKE/view"
run o/r 7 abcdef1 --session $SID
[[ $rc -eq 0 && "$out" != *"not closed"* && ! -f "$FAKE/close.log" ]] && ok "into the default branch there is no note" || bad "default note" "$out"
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
  case_ "$h"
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

# Exemptions by content (#149). apif <api path> <json>: what the fake gh api returns.
apif() { mkdir -p "$FAKE/api"; printf '%s' "$2" >"$FAKE/api/$(printf '%s' "$1" | tr '/.?=' '____')"; }
RB=main  # the release branch cmp_ and rel use
cmp_() { apif "repos/o/r/compare/$RB...$1" "{\"status\":\"$2\",\"total_commits\":0,\"commits\":[]}"; }
case_ backmerge/v1.2.0; rm -rf "$V"; cmp_ $SHA behind; run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "backmerge/* behind the default branch needs no verdict" 0 "no Next message: exempt head backmerge/v1.2.0"
case_ backmerge/v1.2.0; rm -rf "$V"; cmp_ $SHA identical; run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "backmerge/* identical to the default branch needs no verdict" 0 "merged into develop"
case_ backmerge/x; rm -rf "$V"; cmp_ $SHA diverged; run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "a feature diff on backmerge/x needs a verdict" 1 "(backmerge/x not exempt: it has commits not on main)"; nomerge "backmerge feature diff"
case_ backmerge/x main; rm -rf "$V"; cmp_ $SHA behind; run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "backmerge/* into the default branch needs a verdict" 1 "base main is not the profile's integration branch develop"
case_ backmerge/x; rm -rf "$V"; cmp_ $SHA behind; run o/r 7 abcdef1 --session $SID
expect "backmerge/* without the profile needs a verdict" 1 "not the profile's integration branch (none, --ledger)"
case_ backmerge/x; rm -rf "$V"; run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "backmerge/*: an unreadable compare needs a verdict" 1 "not exempt: cannot read its commits: HTTP 404"; nomerge "backmerge compare error"
case_ backmerge/x; cmp_ $SHA diverged; run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "backmerge/* not exempt merges with its own pass" 0 "merged into develop"

# release/*: every commit of compare main...<head> is reviewed, an exempt backmerge or a version bump
C1=c111111111111111111111111111111111111111; C2=c222222222222222222222222222222222222222
C3=c333333333333333333333333333333333333333; C4=c444444444444444444444444444444444444444
SHA3=3333333333333333333333333333333333333333
pr_() { printf '{"number":%s,"state":"%s","headRefName":"%s","headRefOid":"%s","baseRefName":"develop"}' "$@"; }
# rel <commit:prs json>...: a release PR into $RB whose compare lists these commits
rel() {
  case_ release/v1.3.0 "$RB"; rm -rf "$V"; verdict o/r 5 $SHA2
  local c="" g="" i=0 x
  for x in "$@"; do
    c+="${c:+,}{\"sha\":\"${x%%:*}\"}"; g+="${g:+,}\"c$i\":{\"associatedPullRequests\":{\"nodes\":[${x#*:}]}}"; i=$((i+1))
  done
  apif "repos/o/r/compare/$RB...$SHA" "{\"status\":\"ahead\",\"total_commits\":$#,\"commits\":[$c]}"
  printf '{"data":{"repository":{%s}}}' "$g" >"$FAKE/graphql"
}
files_() { apif "repos/o/r/commits/$1" "{\"files\":[$2]}"; }
BUMP='{"filename":"CHANGELOG.md","status":"modified","patch":"@@ -1 +1,2 @@\n+## 1.3.0"},{"filename":"VERSION","status":"modified"},{"filename":"app/package.json","status":"modified","patch":"@@ -2,3 +2,3 @@\n   \"name\": \"x\",\n-  \"version\": \"1.2.0\",\n+  \"version\": \"1.3.0\",\n   \"private\": true"}'
rel "$C1:$(pr_ 5 MERGED feat/5-y $SHA2)" "$C2:$(pr_ 5 MERGED feat/5-y $SHA2),$(pr_ 4 CLOSED feat/4 $SHA3)" \
    "$C3:$(pr_ 6 MERGED backmerge/v1.2.0 $SHA3)" "$C4:"
cmp_ $SHA3 behind; files_ $C4 "$BUMP"
run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "release: reviewed PRs, an exempt backmerge and a version-bump commit merge without a pass of its own" 0 "merged into main"
grep -q "oid:\\\\\"$C1\\\\\"\|oid:\"$C1\"" "$FAKE/graphql.log" && ok "release: commits looked up by oid" || bad "graphql query" "$(cat "$FAKE/graphql.log")"
rel "$C1:$(pr_ 5 MERGED feat/5-y $SHA2)" "$C2:$(pr_ 9 MERGED feat/9-z $SHA3)"; files_ $C2 '{"filename":"src/a.ts","status":"modified","patch":"+x"}'
run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "release with one unreviewed PR needs a verdict" 1 "(release/v1.3.0 not exempt: commits without a reviewed PR: c222222)"; nomerge "release unreviewed"
rel "$C1:$(pr_ 5 MERGED feat/5-y $SHA2)" "$C4:"; files_ $C4 '{"filename":"src/hotfix.ts","status":"modified","patch":"+y"}'
run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "a direct commit on a release branch needs a verdict" 1 "commits without a reviewed PR: c444444"; nomerge "direct commit"
rel "$C4:"; files_ $C4 '{"filename":"package.json","status":"modified","patch":"@@ -5 +5 @@\n-  \"left-pad\": \"1.0.0\"\n+  \"left-pad\": \"9.9.9\""}'
run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "release: a package.json change other than version needs a verdict" 1 "commits without a reviewed PR: c444444"
rel "$C4:"; files_ $C4 '{"filename":"package-lock.json","status":"modified","patch":"-a\n+b"}'
run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "release: a lockfile change needs a verdict" 1 "commits without a reviewed PR: c444444"
rel "$C3:$(pr_ 6 MERGED backmerge/v1.2.0 $SHA3)"; cmp_ $SHA3 diverged; files_ $C3 '{"filename":"src/a.ts","status":"modified","patch":"+z"}'
run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "release: a backmerge PR with its own changes needs a verdict" 1 "commits without a reviewed PR: c333333"
rel "$C1:$(pr_ 5 MERGED feat/5-y $SHA2)"; apif "repos/o/r/compare/main...$SHA" "{\"status\":\"ahead\",\"total_commits\":300,\"commits\":[{\"sha\":\"$C1\"}]}"
run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "release: a cut-off compare needs a verdict" 1 "not exempt: the commit list is cut off at 1 of 300"; nomerge "cut off"
rel "$C1:"; rm -f "$FAKE/api/"*compare*; run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "release: an unreadable compare needs a verdict" 1 "not exempt: cannot read its commits: HTTP 404"
rel "$C1:$(pr_ 5 MERGED feat/5-y $SHA2)"; echo "ERR GraphQL: rate limited" >"$FAKE/graphql"; run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "release: an unreadable PR lookup needs a verdict" 1 "cannot read its commits: GraphQL: rate limited"
rel "$C1:$(pr_ 5 MERGED feat/5-y $SHA2)"; sed -i.bak 's/"baseRefName":"main"/"baseRefName":"develop"/' "$FAKE/view"; run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "release/* not into the default branch needs a verdict" 1 "base develop is not the default branch main"
rel "$C4:"; files_ $C4 '{"filename":"src/x.ts","status":"modified","patch":"+q"}'; verdict o/r 7 "$SHA"
run o/r 7 abcdef1 --session $SID --ledger "$tmp/rel"
expect "release not exempt merges with its own pass" 0 "merged into main"

# Release branch from the profile (#165). rb_profile <release branch text>; br <answer>: what the
# branches API says about rel/prod (no argument: the branch itself; unstubbed: HTTP 404).
B="$tmp/rb"; mkdir -p "$B/coordination"
rb_profile() { printf -- '- Integration branch: `develop`. %s\n' "$1" >"$B/coordination/PROFILE.md"; }
rb_run() { run o/r 7 abcdef1 --session $SID --ledger "$B"; }
br() { local a='{"name":"rel/prod"}'; [[ $# -gt 0 ]] && a="$1"; apif "repos/o/r/branches/rel%2Fprod" "$a"; }
reviewed() { rel "$C1:$(pr_ 5 MERGED feat/5-y $SHA2)"; }
# Unset forms: the default branch, with no lookup (any lookup would answer 502 and refuse)
for line in 'Merge method: merge.' 'Release branch: none.' 'Release branch: `None`' '**Release branch:** NONE.' \
    'Release branch: `<main>`.'; do
  rb_profile "$line"; reviewed; for n in none None NONE main '%3Cmain%3E'; do apif "repos/o/r/branches/$n" "ERR HTTP 502"; done
  rb_run; expect "release branch unset ('$line'): the default branch" 0 "merged into main"
done
reviewed; run o/r 7 abcdef1 --session $SID
expect "no --ledger: release/* uses the default branch" 0 "merged into main"
printf '\377 Release branch: rel/prod.\n' >"$B/coordination/PROFILE.md"; reviewed; rb_run
expect "an unreadable profile: release/* uses the default branch" 0 "merged into main"
rb_profile 'Merge method: merge.'; case_ backmerge/x; rm -rf "$V"; cmp_ $SHA behind; rb_run
expect "no release branch line: backmerge/* compares the default branch" 0 "merged into develop"
# Lookup: 404 falls back, another error, a non-JSON answer or no name is not exempt
rb_profile 'Release branch: `rel/prod`.'
reviewed; br "ERR gh: Branch not found (HTTP 404)"; rb_run
expect "a release branch this repo lacks (404) falls back to the default branch" 0 "merged into main"
for a in 'ERR gh: Server Error (HTTP 502)' 'not json' '{}'; do
  reviewed; br "$a"; rb_run
  expect "release: branch lookup '$a' is not exempt" 1 "release/v1.3.0 not exempt: cannot read"; nomerge "release lookup '$a'"
  case_ backmerge/x; rm -rf "$V"; br "$a"; cmp_ $SHA behind; rb_run
  expect "backmerge: branch lookup '$a' is not exempt" 1 "backmerge/x not exempt: cannot read"; nomerge "backmerge lookup '$a'"
done
# An existing release branch that is not the default: only its compare is stubbed
RB=rel/prod
case_ backmerge/x; rm -rf "$V"; br; cmp_ $SHA identical; rb_run
expect "backmerge/* identical to the release branch needs no verdict" 0 "merged into develop"
case_ backmerge/x; rm -rf "$V"; br; cmp_ $SHA diverged; RB=main cmp_ $SHA behind; rb_run
expect "backmerge/* behind the default but diverged from the release branch" 1 "not exempt: it has commits not on rel/prod"; nomerge "backmerge diverged from R"
reviewed; br; rb_run
expect "release/* into the release branch needs no verdict" 0 "merged into rel/prod"
reviewed; br; sed -i.bak 's#"baseRefName":"rel/prod"#"baseRefName":"main"#' "$FAKE/view"; rb_run
expect "release/* into the default branch, not the release branch" 1 "base main is not the release branch rel/prod"; nomerge "release into default"
rel "$C3:$(pr_ 6 MERGED backmerge/v1.2.0 $SHA3)"; br; cmp_ $SHA3 behind; rb_run
expect "release: a backmerge behind the release branch counts" 0 "merged into rel/prod"
rel "$C3:$(pr_ 6 MERGED backmerge/v1.2.0 $SHA3)"; br; cmp_ $SHA3 diverged; RB=main cmp_ $SHA3 behind
files_ $C3 '{"filename":"src/a.ts","status":"modified","patch":"+z"}'; rb_run
expect "release: a backmerge diverged from the release branch needs a verdict" 1 "commits without a reviewed PR: c333333"; nomerge "release backmerge diverged"
RB=main
# Renamed R (#180): an answer named exactly the default branch uses it, with the same calls
rb_profile 'Release branch: `rel/prod`.'
reviewed; br '{"name":"main"}'; rb_run
expect "release: R renamed to the default branch uses it" 0 "merged into main"
case_ backmerge/x; rm -rf "$V"; br '{"name":"main"}'; cmp_ $SHA behind; rb_run
expect "backmerge: R renamed to the default branch uses it" 0 "merged into develop"
[[ "$(grep -c . "$FAKE/api.log")" == 2 && "$(grep -c 'branches/' "$FAKE/api.log")" == 1 ]] \
  && ok "renamed R: one branch lookup, one compare" || bad "renamed R call count" "$(cat "$FAKE/api.log")"
# Any other name, even one differing only in case, is not exempt and is never compared
for n in rel/live Main; do
  case_ backmerge/x; rm -rf "$V"; br "{\"name\":\"$n\"}"; cmp_ $SHA behind; RB=$n cmp_ $SHA behind; rb_run
  expect "backmerge: R renamed to '$n' is not exempt" 1 "backmerge/x not exempt: cannot read its commits"; nomerge "renamed $n"
  ! grep -q "compare/$n" "$FAKE/api.log" && ok "renamed to '$n': no compare/$n call" || bad "compare/$n called" "$(cat "$FAKE/api.log")"
done
# R equal to the default branch: no lookup; unknown default: not exempt whatever R is
rb_profile 'Release branch: main.'; reviewed; apif "repos/o/r/branches/main" "ERR HTTP 502"; rb_run
expect "release branch = default: no lookup, release stays exempt" 0 "merged into main"
case_ backmerge/x; rm -rf "$V"; apif "repos/o/r/branches/main" "ERR HTTP 502"; cmp_ $SHA behind; rb_run
expect "release branch = default: no lookup, backmerge stays exempt" 0 "merged into develop"
rb_profile 'Release branch: rel/prod.'; case_ backmerge/x; rm -rf "$V"; br; : >"$FAKE/default"; RB=rel/prod cmp_ $SHA behind; rb_run
expect "unknown default branch with a release branch set is not exempt" 1 "not exempt: default branch unknown"; nomerge "unknown default"
# A feature PR never looks the branch up (the runs lookup proves the api log is written)
printf -- '- Integration branch: develop. Release branch: rel/prod.\n- Repos without PR CI: o/r.\n' >"$B/coordination/PROFILE.md"
case_; br "ERR HTTP 502"; echo "ERR no checks reported on the 'feat' branch" >"$FAKE/checks"
apif "repos/o/r/actions/runs?head_sha=$SHA" '{"total_count":0}'; rb_run
expect "feature PR with a pass merges whatever the release branch lookup would say" 0 "merged into develop"
[[ -f "$FAKE/api.log" ]] && ! grep -q 'branches/' "$FAKE/api.log" && ok "feature PR: no branches/ call" \
  || bad "feature PR: no branches/ call" "$(cat "$FAKE/api.log" 2>&1)"

# A skipped Reviewer output is shown when it names this PR and head
case_; rm -rf "$V"; mkdir -p "$V"; echo "2026-12-07T00:00:00Z o/r#7 $SHA first line is 'Verdict: APPROVE | x', not Verdict: APPROVE" >"$V/.last-skip"
run o/r 7 abcdef1 --session $SID
expect "a matching skip reason is shown" 1 "; the Reviewer's last output was skipped: first line is"
echo "2026-12-07T00:00:00Z o/r#8 $SHA no Head" >"$V/.last-skip"; run o/r 7 abcdef1 --session $SID
[[ "$out" != *skipped* ]] && ok "a skip for another PR is not shown" || bad "skip for another PR shown" "$out"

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

# Repos without PR CI (#164). noci_case [profile line] [runs answer]: no checks on the head, the
# profile holds the line, the runs API answers (default: no run).
N="$tmp/noci"; mkdir -p "$N/coordination"
RUNS="repos/o/r/actions/runs?head_sha=$SHA"; NORUN='{"total_count":0,"workflow_runs":[]}'
noci_case() {
  case_; echo "ERR no checks reported on the 'feat' branch" >"$FAKE/checks"
  printf -- '- Integration branch: develop.\n%s\n' "${1-- Repos without PR CI: o/r.}" >"$N/coordination/PROFILE.md"
  apif "$RUNS" "${2-$NORUN}"
}
noci_run() { run o/r 7 abcdef1 --session $SID --ledger "$N"; }
noci_refused() { # name needle
  expect "$1" 1 "$2"; nomerge "$1"; [[ "$(lines)" == 1 ]] && ok "$1: one line" || bad "$1: one line" "$out"; }
noci_case; noci_run
expect "listed repo with no checks and no run merges" 0 "merged into develop (merge, abcdef1); no CI (profile); closed o/r#12"
[[ "$(printf '%s\n' "$out" | head -n 1)" == *"no CI (profile)"* && "$(lines)" -le 6 ]] \
  && ok "no-CI merge: marked on line 1, at most 6 lines" || bad "no-CI merge output" "$out"
noci_case; run o/r 7 abcdef1 --session $SID --ledger "$N" --per-issue "Agent: core #12" --repo-dir "$tmp/g/repo"
[[ $rc -eq 0 && "$out" == *"no CI (profile)"* && "$out" == *archive:* && "$(lines)" -le 6 ]] && ok "no-CI per-issue merge is at most 6 lines" || bad "no-CI per-issue lines" "$out"
noci_case '- Repos without PR CI: o/a, O/R.'; noci_run
expect "second item, other case, trailing period merges" 0 "no CI (profile)"
noci_case; touch "$FAKE/state-fail"; noci_run
expect "unknown merge state still says no CI" 4 "merge state unknown; no CI (profile)"
case_; mkdir -p "$N/coordination"; echo "- Repos without PR CI: o/r." >"$N/coordination/PROFILE.md"; noci_run
[[ $rc -eq 0 && "$out" != *"no CI"* ]] && ok "listed repo with green checks is not marked no CI" || bad "listed with checks" "$out"

for line in '- Integration branch: develop.' '- Repos without PR CI: none.' \
    '- Repos without PR CI: <owner/repo, ...>.' 'We have no list of Repos without PR CI: o/r.' \
    '  - Repos without PR CI: o/r.' $'```\n- Repos without PR CI: o/r.\n```' \
    '- Repos without PR CI: o/r2.' '- Repos without PR CI: o/*.' '- Repos without PR CI: none, o/r' \
    '- Repos without PR CI: o/a (not o/r), o/r' $'- Repos without PR CI: none.\n- Repos without PR CI: o/r.'; do
  noci_case "$line"; noci_run
  noci_refused "not listed: '${line//$'\n'/ / }'" "refused: no CI checks on abcdef1"
done
noci_case '- Repos without PR CI: none.'; noci_run
[[ "$out" == *"the owner decides that line (a DECISIONS.md row)"* && "$out" != *"by hand"* && "$out" != *--ledger* ]] \
  && ok "unlisted refusal: owner decides, no hand merge, no --ledger hint" || bad "unlisted refusal text" "$out"
noci_case; run o/r 7 abcdef1 --session $SID
noci_refused "no --ledger lists nothing" "pass --ledger so the profile is read"
[[ "$out" == *"the owner decides"* && "$out" != *"by hand"* ]] && ok "no --ledger refusal: owner decides" || bad "no --ledger text" "$out"
noci_case; rm "$N/coordination/PROFILE.md"; noci_run
noci_refused "--ledger without PROFILE.md lists nothing" "refused: no CI checks"
if [[ "$(id -u)" != 0 ]]; then
  noci_case; chmod 000 "$N/coordination/PROFILE.md"; noci_run; chmod 600 "$N/coordination/PROFILE.md"
  expect "unreadable PROFILE.md lists nothing" 1 "refused: no CI checks"; nomerge "unreadable PROFILE.md"
fi
noci_case; rm -rf "$V"; noci_run
noci_refused "listed repo still needs a Reviewer pass" "no Reviewer pass recorded"
noci_case; echo '[{"name":"t","bucket":"fail"}]' >"$FAKE/checks"; noci_run
noci_refused "listed repo with a failed check" "CI red on abcdef1: t"
noci_case; echo '[{"name":"t","bucket":"pending"}]' >"$FAKE/checks"; noci_run
noci_refused "listed repo with a pending check" "CI pending on abcdef1: t"
noci_case '- Repos without PR CI: o/r.' '{"total_count":1,"workflow_runs":[{}]}'; noci_run
noci_refused "listed repo with a run for the head" "GitHub has 1 workflow run(s) for this head"
for a in 'ERR HTTP 502' 'not json' '{"workflow_runs":[]}' '[]' '{"total_count":"0"}' '{"total_count":false}'; do
  noci_case '- Repos without PR CI: o/r.' "$a"; noci_run
  noci_refused "runs answer '$a'" "cannot read the workflow runs"
done
noci_case; { echo "- Repos without PR CI: o/r."; echo "- Owner approves merges into: develop."; } >"$N/coordination/PROFILE.md"; noci_run
expect "listed repo, owner-approved base without --owner-approved" 1 "need the owner's approval"; nomerge "no-CI owner base"
noci_case; echo "ERR HTTP 500" >"$FAKE/checks"; noci_run
expect "listed repo, another pr checks error exits 2" 2 "error: gh pr checks: HTTP 500"; nomerge "checks error"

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
