#!/usr/bin/env bash
# scripts/audit-check.sh (#189) on a throwaway ledger and unit with a fake gh: every step of the
# former audit checklist is scripted or kept by hand in audit.md; a clean project has no
# finding; each check reports its failure; what cannot be read is "unchecked", never silent.
set -uo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
plugin="$root/plugins/coordinator"; ac="$plugin/scripts/audit-check.sh"
audit="$plugin/skills/coordinator/references/procedures/audit.md"
w="$root/tests/.work/audit-check"; rm -rf "${w:?}"; mkdir -p "$w/fx" "$w/home"
w="$(cd "$w" && pwd -P)"
export COORDINATOR_HOME="$w/home" GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
export COORDINATOR_GH="$w/gh" FX="$w/fx"
unset COORDINATOR_STALL_MINUTES
pass=0; failn=0
ok()  { pass=$((pass+1)); echo "PASS $1"; }
bad() { failn=$((failn+1)); printf 'FAIL %s\n%s\n' "$1" "${2:-}"; }
has() { [[ "$2" == *"$3"* ]] && ok "$1" || bad "$1 (want: $3)" "$2"; }
hasnt() { [[ "$2" != *"$3"* ]] && ok "$1" || bad "$1 (unwanted: $3)" "$2"; }

echo "--- no former step is lost"
# "<former step>|script|<check id>" or "<former step>|hand|<text audit.md keeps>"
steps='1 lint errors|script|lint
1 install the pre-commit hook, again after an upgrade|script|hook
2 open PRs and issues against In progress and the roadmap|script|drift
2 integration ahead of release against the ledger|script|drift
3 every open issue in a group|script|groups
3 safety ceiling|script|ceiling
3 complete and unreleased group|script|groups
3 reviews due|hand|**Reviews due**
4 idle units|script|idle
5 backlog depth|script|backlog
6 every UNVERIFIED has a row, covered rows removed|hand|every `UNVERIFIED` in recent merge notes has a row
6 debt fields filled, agent rows get an issue|script|debt
7 delegations have a date|script|lint
7 delegations still valid|hand|every entry under "Active delegations" is still valid
8 decisions recorded|hand|has a row in `DECISIONS.md`
9 one home per fact|hand|**One home per fact:**
9 unit instruction files|script|agents
10 profile fit|hand|**Profile fit:**
10 owner merge line exists|script|profile
10 owner merge asks|hand|**Owner merge asks:**
11 auto_archive_on_pr_close off|hand|auto_archive_on_pr_close
11 merged sessions, one archive line, (old) sessions|script|sessions
12 pending starts|script|pending
13 worktrees|script|worktrees
14 running kit, rotate|hand|**Kit upgrade**
14 newest release|script|kit
14 ledger hook|script|hook
14 lock and Tools line per unit|script|lean
14 reportTo per unit|script|reportto
14 missing upgrade steps|script|kit
15 stalled workers|script|stalls
16 give-ups|script|giveups
end commit the ledger and report|hand|Commit the ledger'
ids="$(bash "$ac" --list | cut -f1)"
flat="$(tr '\n' ' ' <"$audit" | tr -s ' ')"
while IFS='|' read -r step how what; do
  if [[ "$how" == script ]]; then
    grep -qx -- "$what" <<<"$ids" && ok "step $step: check $what" || bad "step $step: no check $what"
  else
    [[ "$flat" == *"$what"* ]] && ok "step $step: by hand" || bad "step $step: audit.md lost \"$what\""
  fi
done <<<"$steps"
has "audit.md runs the script" "$flat" 'audit-check.sh" <ledger-dir>'
for n in '#[0-9]' 'Semi Group'; do
  grep -q "$n" "$audit" && bad "audit.md still has $n" || ok "audit.md has no $n"
done

cat >"$w/gh" <<'GH'
#!/usr/bin/env bash
[[ -f "$FX/down" ]] && { echo "gh: no network" >&2; exit 1; }
case "$1 $2" in
  "issue list") cat "$FX/issues.json" ;;
  "pr list") if [[ "$*" == *--head* ]]; then echo 0; else cat "$FX/prs.json"; fi ;;
  "release view") cat "$FX/release.json" ;;
  api\ repos/acme/app/compare/*) cat "$FX/compare.json" ;;
  *) echo "gh: unexpected $*" >&2; exit 1 ;;
esac
GH
chmod +x "$w/gh"

version="$(sed -n 's/^ *"version": *"\([0-9.]*\)".*/\1/p' "$plugin/.claude-plugin/plugin.json")"
today="$(date +%Y-%m-%d)"
git init -q --bare "$w/remote.git"
git init -q -b main "$w/app"; U="$w/app"
git -C "$U" config url."$w/remote.git".insteadOf https://github.com/acme/app.git
git -C "$U" remote add origin https://github.com/acme/app.git
mkdir -p "$U/.claude"; echo '{}' >"$U/.claude/lean-tools.lock.json"
printf '# app\n' >"$U/AGENTS.md"; printf '@AGENTS.md\n' >"$U/CLAUDE.md"
printf '.claude/worktrees/\n' >"$U/.gitignore"
git -C "$U" add -A; git -C "$U" commit -q -m init
git -C "$U" push -q origin main; git -C "$U" push -q origin main:develop
git -C "$U" config coordinator.reportTo "Coordinator: demo"

L="$w/ledger"; mkdir -p "$L/coordination"; git init -q -b main "$L"
bash "$plugin/scripts/install-guards.sh" "$L" >/dev/null 2>&1   # not a ledger yet: pre-push only
clean_ledger() {
  cat >"$L/COORDINATION.md" <<EOF
# demo: coordination ledger

Updated: $today
Kit: $version

## Units

| Unit | Released | Integration ahead by | In progress | Blocked on |
|---|---|---|---|---|
| app | v1.0.0 | 1 PR, since $today | #11, agent | nothing |

## Owner queue (in order)

1. Nothing.

## Pending starts

- none

## Active delegations

- none
EOF
  cat >"$L/coordination/PROFILE.md" <<'EOF'
# demo: project profile

## 2. Units

| Unit | Repo / path | Owns | Tools | Session | Released by | Release |
|---|---|---|---|---|---|---|
| app | acme/app | all | none | per-issue | coordinator, 1 day | by group |

## 4. Flow

- Integration branch: `develop`. Release branch: `main`. Merge method: merge commit.
- Owner approves merges into: none.
EOF
  cat >"$L/coordination/ROADMAP.md" <<'EOF'
# demo: roadmap

## Backlog per unit: release groups (ordered)

    #### Group Example → v0.1.0 (large)
    1. acme/web#999 An example, not an item

### app

#### Group Filters → v1.1.0 (large)
1. acme/app#11 First
2. acme/app#12 Second
3. #13 Third

## Verification debt

| What | Where | Verified by | Unit | Since | Waits on |
|---|---|---|---|---|---|
| <claim> | <PR> | <check> | <unit> | <YYYY-MM-DD> | <agent> |
EOF
  printf '# set-up\n' >"$L/coordination/README.md"
  printf '# decisions\n\n| ID | Date | By | Binds | Decision |\n|---|---|---|---|---|\n' >"$L/coordination/DECISIONS.md"
}
clean_ledger
bash "$plugin/scripts/install-guards.sh" "$L" >/dev/null 2>&1
git -C "$L" add -A; git -C "$L" commit -q -m "audit: start"
clean_gh() {
  rm -f "$FX/down"
  echo '[{"number":11,"title":"a","labels":[{"name":"task"}]},{"number":12,"title":"b","labels":[{"name":"task"}]},{"number":13,"title":"c","labels":[{"name":"task"}]}]' >"$FX/issues.json"
  echo '[{"number":20,"headRefName":"claude/11-first"}]' >"$FX/prs.json"
  echo '{"ahead_by":3,"commits":[{"commit":{"message":"a"}},{"commit":{"message":"Merge pull request #19 from acme/claude/10-x"}},{"commit":{"message":"Merge pull request #18 from acme/backmerge/v1.0.0"}}]}' >"$FX/compare.json"
  echo "{\"tagName\":\"v$version\"}" >"$FX/release.json"
}
clean_gh
echo '[]' >"$w/sessions.json"
run() { bash "$ac" "$L" "$U" --sessions "$w/sessions.json" "$@" 2>&1; }

echo "--- a clean project"
o="$(run)"
[[ "$o" == "audit-check: 0 finding(s), 0 unchecked" ]] && ok "clean: no finding, nothing unchecked" || bad "clean project reports" "$o"

sed -i.bak 's/^- Integration branch: `develop`. Release branch: `main`./- Integration and release branch: `main`./' "$L/coordination/PROFILE.md"
o="$(run)"
hasnt "one branch for both: nothing to compare" "$o" "commits ahead"
mv "$L/coordination/PROFILE.md.bak" "$L/coordination/PROFILE.md"

echo "--- the ceiling of the unit's Release cell, merge methods"
cp "$L/COORDINATION.md" "$w/c.bak"; cp "$L/coordination/PROFILE.md" "$w/p.bak"
ago="$(date -v-10d +%Y-%m-%d 2>/dev/null || date -d '10 days ago' +%Y-%m-%d)"
sed -i.bak "s/| 1 PR, since $today |/| 9 PRs, since $ago |/" "$L/COORDINATION.md"
o="$(run)"; hasnt "9 PRs, 10 days: inside the default ceiling" "$o" "ceiling: "
sed -i.bak 's/| by group |/| by group; ceiling 1 week or 8 PRs |/' "$L/coordination/PROFILE.md"
o="$(run)"
has "a ceiling below the default" "$o" "ceiling: app: 9 PRs ahead (ceiling 8), ahead for 10 days (ceiling 7)"
sed -i.bak 's/ceiling 1 week or 8 PRs/ceiling 4 weeks or 20 PRs/' "$L/coordination/PROFILE.md"
sed -i.bak "s/since $ago/since $(date -v-20d +%Y-%m-%d 2>/dev/null || date -d '20 days ago' +%Y-%m-%d)/" "$L/COORDINATION.md"
o="$(run)"; hasnt "a longer ceiling: no 14-day warning either" "$o" "safety ceiling"
cp "$w/c.bak" "$L/COORDINATION.md"; cp "$w/p.bak" "$L/coordination/PROFILE.md"
cp "$w/c.bak" "$L/COORDINATION.md"; cp "$w/p.bak" "$L/coordination/PROFILE.md"
ago20="$(date -v-20d +%Y-%m-%d 2>/dev/null || date -d '20 days ago' +%Y-%m-%d)"
sed -i.bak "s/| 1 PR, since $today |/| some PRs, since $ago20 |/" "$L/COORDINATION.md"
touch "$FX/down"; o="$(run)"; rm "$FX/down"
has "an unreadable ahead cell and no GitHub count: the days still count" "$o" "ceiling: app: ahead for 20 days (ceiling 14)"
echo CEILING_DAYS=28 >"$L/.ledger-lint"
o="$(run)"; hasnt ".ledger-lint CEILING_DAYS is honoured" "$o" "ceiling"
sed -i.bak 's/| by group |/| ceiling 2 weeks or 15 PRs |/' "$L/coordination/PROFILE.md"
o="$(run)"; hasnt "and the template's default ceiling does not mask it" "$o" "ceiling: "
sed -i.bak 's/ceiling 2 weeks or 15 PRs/ceiling 1 week/' "$L/coordination/PROFILE.md"
o="$(run)"; has "a unit's own ceiling still wins" "$o" "ahead for 20 days (ceiling 7)"
rm -f "$L/.ledger-lint"; cp "$w/c.bak" "$L/COORDINATION.md"; cp "$w/p.bak" "$L/coordination/PROFILE.md"
echo '{"ahead_by":2,"commits":[{"commit":{"message":"fix a"}},{"commit":{"message":"fix b"}}]}' >"$FX/compare.json"
o="$(run)"
has "rebased commits without a PR number: by hand" "$o" "unchecked drift: acme/app: 2 commits ahead carry no PR number"
hasnt "no false count of 0" "$o" "GitHub 0"
sed -i.bak 's/Merge method: merge commit/Merge method: rebase/' "$L/coordination/PROFILE.md"
echo '{"ahead_by":1,"commits":[{"commit":{"message":"fix a (#3)"}}]}' >"$FX/compare.json"
o="$(run)"; has "a rebase profile: an issue number is no PR count" "$o" "1 commits ahead carry no PR number"
cp "$w/p.bak" "$L/coordination/PROFILE.md"
sed -i.bak "s/| 1 PR, since $today |/| 0 |/" "$L/COORDINATION.md"
echo '{"ahead_by":1,"commits":[{"commit":{"message":"Merge pull request #18 from acme/backmerge/v1.0.0"}}]}' >"$FX/compare.json"
o="$(run)"; hasnt "only the back-merge ahead, ledger 0: nothing" "$o" "drift: "
cp "$w/c.bak" "$L/COORDINATION.md"; rm -f "$L/COORDINATION.md.bak" "$L/coordination/PROFILE.md.bak"
clean_gh

echo "--- a standing agent is not archived for a merged PR"
merged() { printf '[{"title":"%s","cwd":"%s","prState":"MERGED"}]' "$1" "$2" >"$w/sessions.json"; run; }
o="$(merged "app work" "$U")"; has "a per-issue unit, by cwd" "$o" "'app work': its PR merged; a per-issue agent is archived now"
o="$(merged "Agent: app #11" "$L")"; has "a per-issue unit, by name from the ledger folder" "$o" "a per-issue agent is archived now"
o="$(merged "some work" "$L")"; has "no unit known: said conditionally" "$o" "if it is a per-issue agent"
o="$(merged "Agent: other" "$L")"; hasnt "a standing name without an issue" "$o" "its PR merged"
sed -i.bak 's/| per-issue |/| standing |/' "$L/coordination/PROFILE.md"
o="$(merged "app work" "$U")"; hasnt "a standing unit, by cwd" "$o" "its PR merged"
o="$(merged "Agent: app" "$L")"; hasnt "a standing unit, by name" "$o" "its PR merged"
cp "$w/p.bak" "$L/coordination/PROFILE.md"; rm -f "$L/coordination/PROFILE.md.bak"; echo '[]' >"$w/sessions.json"

echo "--- every check reports"
python3 -I - "$L" <<'PY'
import sys
L = sys.argv[1]
def sub(f, old, new):
    p = L + "/" + f
    t = open(p, encoding="utf-8").read()
    assert old in t, (f, old)
    open(p, "w", encoding="utf-8").write(t.replace(old, new, 1))
sub("COORDINATION.md", "| 1 PR, since", "| 17 PRs, since")
sub("COORDINATION.md", "| #11, agent |", "| #7, agent |")
sub("COORDINATION.md", "1. Nothing.", "1. Archive session a.\n2. Archive session b.")
sub("COORDINATION.md", "## Pending starts\n\n- none", "## Pending starts\n\n- 2026-01-01, app agent, app, #12, brief")
sub("COORDINATION.md", "Kit: ", "Kit: 0.1.0 was ")
sub("coordination/PROFILE.md", "| all | none |", "| all |  |")
sub("coordination/PROFILE.md", "- Owner approves merges into: none.\n", "")
sub("coordination/ROADMAP.md", "2. acme/app#12 Second\n3. #13 Third", "2. acme/app#5 Closed\n3. #13 Third\n\n#### Group Old → v1.0.1 (small)\n1. acme/app#4 Gone")
sub("coordination/ROADMAP.md", "| <claim> | <PR> | <check> | <unit> | <YYYY-MM-DD> | <agent> |", "| login works | PR | browser |  | 2026-01-01 | agent |")
PY
sed -i.bak 's/^Kit: 0.1.0 was .*/Kit: 0.1.0/' "$L/COORDINATION.md"; rm -f "$L/COORDINATION.md.bak"
rm -f "$L/.git/hooks/pre-commit"
echo '[{"number":12,"title":"b","labels":[{"name":"task"}]},{"number":30,"title":"loose","labels":[]},{"number":13,"title":"c","labels":[{"name":"task"}]}]' >"$FX/issues.json"
echo '[{"number":21,"headRefName":"claude/99-stray"}]' >"$FX/prs.json"
echo '{"tagName":"v99.0.0"}' >"$FX/release.json"
git -C "$U" rm -q CLAUDE.md .claude/lean-tools.lock.json; git -C "$U" commit -q -m drop
git -C "$U" push -q origin main main:develop
git -C "$U" config --unset coordinator.reportTo
# a finished worktree and a stalled one (unsaved work of In progress #7)
git -C "$U" worktree add -q "$U/.claude/worktrees/done" -b claude/6-done >/dev/null 2>&1
git -C "$U" worktree add -q "$U/.claude/worktrees/stall" -b claude/7-stall >/dev/null 2>&1
echo x >"$U/.claude/worktrees/stall/new.txt"
for d in done stall; do
  find "$U/.claude/worktrees/$d" -path '*/.git' -prune -o -print0 | xargs -0 touch -t 202601010000
  for p in HEAD index logs/HEAD; do
    f="$U/.git/worktrees/$d/$p"; [[ -e "$f" ]] && touch -t 202601010000 "$f"
  done
done
GIT_COMMITTER_DATE=2026-01-01T00:00:00 git -C "$U" commit -q --amend --no-edit --date=2026-01-01T00:00:00
git -C "$U" push -q -f origin main main:develop
git -C "$U/.claude/worktrees/stall" reset -q --soft main; git -C "$U/.claude/worktrees/done" reset -q --hard main
for d in done stall; do
  for p in HEAD index logs/HEAD; do f="$U/.git/worktrees/$d/$p"; [[ -e "$f" ]] && touch -t 202601010000 "$f"; done
  find "$U/.claude/worktrees/$d" -path '*/.git' -prune -o -print0 | xargs -0 touch -t 202601010000
done
printf '[{"title":"app agent","cwd":"%s","prState":"MERGED","branch":"claude/10-x"},{"title":"app (old)","cwd":"%s","isRunning":true},{"title":"linked only","cwd":"%s","prState":"MERGED","prLinkedByClaude":true},{"title":"other project","cwd":"%s/elsewhere","prState":"MERGED"}]' "$U" "$U" "$U" "$w" >"$w/sessions.json"
printf '%sT10:00:00Z next-guard s1 k1\n' "$today" >"$w/home/give-ups.log"
o="$(run)"
for id in $ids; do
  grep -q "^$id: " <<<"$o" && ok "$id reports" || bad "$id reports nothing" "$o"
done
has "a closed In progress issue" "$o" "drift: app: In progress names #7"
has "an open PR the ledger misses" "$o" "drift: acme/app: open PR #21 (claude/99-stray)"
has "a closed issue not DONE" "$o" "#5 is closed and not marked DONE"
has "over the default ceiling" "$o" "ceiling: app: 17 PRs ahead (ceiling 15)"
has "PRs ahead against the ledger, back-merges not counted" "$o" "the ledger says 17 PRs ahead, GitHub 1 (3 commits)"
has "an issue outside every group" "$o" "open issues in no release group of ROADMAP.md: #12 #30"
has "an idle unit, its stale number aside" "$o" "idle: app: nothing in progress, 1 waiting, next #13"
has "a complete unreleased group" "$o" "'Group Old → v1.0.1 (small)' has every issue closed"
has "debt fields" "$o" "debt row without unit"
has "debt on an agent without an issue" "$o" "debt waits on an agent with no issue"
has "a merged PR session" "$o" "'app agent': its PR merged; a per-issue"
has "a working (old) session" "$o" "'app (old)' is working"
hasnt "another project's session is left out" "$o" "other project"
has "a PR Claude linked (an agent started from the ledger folder) is checked too" "$o" "'linked only': its PR merged (PR linked by Claude"
has "the upgrade steps" "$o" "Kit: 0.1.0, this kit is $version"
has "a newer release" "$o" "installed $version, newest release 99.0.0"
has "stall ask with its action" "$o" "-> send that worker ONE message"
has "give-up lines" "$o" "giveups: ${today}T10:00:00Z next-guard s1 k1"
[[ ! -d "$U/.claude/worktrees/done" ]] && bad "removed without --apply" || ok "without --apply nothing is removed"
has "finished worktree counted" "$o" "not removed"

echo "--- --apply and a cut-off session list"
o="$(run --apply --limit 3)"
has "a list as long as its limit is unchecked" "$o" "unchecked sessions: the list has 4 rows"
has "it names --limit" "$o" "pass it as --limit <n>"
[[ -d "$U/.claude/worktrees/done" ]] && ok "a cut-off list removes nothing" || bad "removed on a cut-off list" "$o"
o="$(run --apply)"
[[ ! -d "$U/.claude/worktrees/done" && -d "$U/.claude/worktrees/stall" ]] \
  && ok "--apply removes the finished worktree only" || bad "--apply" "$o"

echo "--- a prune that fails, dies or hangs is not clean"
cp -R "$plugin" "$w/fake"
fake() { # <body of prune-worktrees.sh> [args]
  printf '#!/usr/bin/env bash\n%s\n' "$1" >"$w/fake/scripts/prune-worktrees.sh"; shift
  bash "$w/fake/scripts/audit-check.sh" "$L" "$U" --sessions "$w/sessions.json" "$@" 2>&1
}
o="$(fake 'echo "prune-worktrees: jq is required" >&2; exit 2')"
has "bad arguments or no jq" "$o" "unchecked worktrees: prune-worktrees.sh did not finish (prune-worktrees: jq is required)"
o="$(fake 'echo "STRAY /x: not registered"; kill -9 $$')"
has "killed halfway: unchecked" "$o" "unchecked worktrees: prune-worktrees.sh did not finish"
has "what it found is still shown" "$o" "worktrees: STRAY /x"
o="$(fake 'exit 0')"
has "no Summary line" "$o" "unchecked worktrees: prune-worktrees.sh did not finish"
o="$(COORDINATOR_AUDIT_TIMEOUT=5 fake 'sleep 60')"
has "hangs: unchecked" "$o" "unchecked worktrees: prune-worktrees.sh did not finish (no answer in 5s)"
o="$(COORDINATOR_AUDIT_TIMEOUT=5 fake "sleep 8; : >'$w/removed'; echo 'Summary: 1 removed, 0 kept'" --apply)"
[[ -f "$w/removed" ]] && ok "--apply: no timeout cuts the removal off" || bad "--apply was cut off" "$o"
hasnt "and it is not unchecked" "$o" "unchecked worktrees"

echo "--- what cannot be read is said"
o="$(bash "$ac" "$L" "$U" 2>&1)"
has "no --sessions: sessions unchecked" "$o" "unchecked sessions: no --sessions"
has "no --sessions: worktrees unchecked" "$o" "unchecked worktrees: no --sessions"
touch "$FX/down"
o="$(run)"
has "gh down: open issues unchecked" "$o" "unchecked drift: acme/app: open issues: gh: no network"
has "gh down: the release unchecked" "$o" "unchecked kit: newest release"
has "gh down: the other checks still run" "$o" "pending: "
hasnt "gh down: no false closed issue" "$o" "is not an open issue"
o="$(bash "$ac" "$L" 2>&1)"; rc=$?
[[ $rc -eq 2 ]] && ok "no unit checkout: usage, exit 2" || bad "no unit: rc $rc" "$o"

echo "passed $pass, failed $failn"
[[ $failn -eq 0 ]]
