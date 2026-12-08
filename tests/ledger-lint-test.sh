#!/usr/bin/env bash
# ledger-lint.sh against small ledgers: a fresh one from init-ledger.sh must pass; each rule
# must fire on a ledger that breaks it.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scripts="$root/plugins/coordinator/scripts"
w="$root/tests/.work/lint"; rm -rf "${w:?}"; mkdir -p "$w"

pass=0; failn=0
# expect_lint <name> <ok|fail> <dir> [text the output must contain]
expect_lint() {
  local name="$1" want="$2" dir="$3" needle="${4:-}" out rc=0
  out="$(bash "$scripts/ledger-lint.sh" "$dir" 2>&1)" || rc=$?
  local got=ok; [[ $rc -ne 0 ]] && got=fail
  if [[ "$got" == "$want" && ( -z "$needle" || "$out" == *"$needle"* ) ]]; then
    pass=$((pass+1)); printf 'PASS %-4s %s\n' "$got" "$name"
  else
    failn=$((failn+1)); printf 'FAIL got %s want %s (%s): %s\n%s\n' "$got" "$want" "$needle" "$name" "$out"
  fi
}
fresh() { rm -rf "${w:?}/$1"; bash "$scripts/init-ledger.sh" "$w/$1" --name Demo --owner someone >/dev/null; }

fresh a
expect_lint "fresh ledger" ok "$w/a" "0 error(s)"
expect_lint "fresh profile warns about unfilled fields" ok "$w/a" "fields to fill"
kv="$(sed -n 's/^ *"version": *"\([^"]*\)".*/\1/p' "$scripts/../.claude-plugin/plugin.json" | head -n 1)"
if grep -q "^Kit: $kv (" "$w/a/COORDINATION.md"; then pass=$((pass+1)); echo "PASS init-ledger writes the 'Kit: $kv' line (#54)"
else failn=$((failn+1)); echo "FAIL init-ledger 'Kit:' line"; grep -n Kit "$w/a/COORDINATION.md" || true; fi

bash "$scripts/init-ledger.sh" "$w/a" --name Other >/dev/null
if grep -q '^# Demo' "$w/a/COORDINATION.md"; then pass=$((pass+1)); echo "PASS init-ledger keeps existing files"
else failn=$((failn+1)); echo "FAIL init-ledger overwrote COORDINATION.md"; fi

rm -rf "$w/ws"; bash "$scripts/init-ledger.sh" "$w/ws" --name Demo --workspace >/dev/null
if grep -qx '!/coordination/' "$w/ws/.gitignore"; then pass=$((pass+1)); echo "PASS --workspace writes .gitignore"
else failn=$((failn+1)); echo "FAIL --workspace .gitignore"; fi

fresh b; rm "$w/b/coordination/ROADMAP.md"
expect_lint "missing file" fail "$w/b" "coordination/ROADMAP.md: missing"

fresh c; for i in $(seq 1 90); do echo "- item $i" >> "$w/c/COORDINATION.md"; done
expect_lint "over the line budget" fail "$w/c" "budget 80"
printf 'MAX_LINES=200\n' > "$w/c/.ledger-lint"
expect_lint "budget from .ledger-lint" ok "$w/c"

fresh d; printf -- '- %s\n' "$(printf 'x%.0s' $(seq 1 300))" >> "$w/d/COORDINATION.md"
expect_lint "long line" fail "$w/d" "line of"

fresh e; sed -i.bak '/^Updated:/d' "$w/e/COORDINATION.md"; rm "$w/e/COORDINATION.md.bak"
expect_lint "no Updated line" fail "$w/e" "no 'Updated: YYYY-MM-DD' line"

fresh f; echo "- agent session local_5f0940bb is busy" >> "$w/f/COORDINATION.md"
expect_lint "session id" fail "$w/f" "session id"

fresh g; echo "Memory lives in /Users/someone/.claude/projects/x" > "$w/g/coordination/memory/note.md"
expect_lint "home path in a memory copy" fail "$w/g" "home path /Users/someone"

fresh h; echo "- waiting on C-042" >> "$w/h/COORDINATION.md"
expect_lint "cited decision without a row" fail "$w/h" "C-042 is cited"
echo "| C-042 | 2026-01-01 | owner | all | Something. |" >> "$w/h/coordination/DECISIONS.md"
expect_lint "decision row added" ok "$w/h"
echo "| C-042 | 2026-01-02 | owner | all | Again. |" >> "$w/h/coordination/DECISIONS.md"
expect_lint "duplicate decision id" fail "$w/h" "more than one row"

fresh i; echo "Project {{PROJECT_NAME}}" >> "$w/i/coordination/ROADMAP.md"
expect_lint "placeholder left" fail "$w/i" "placeholder"

fresh j; sed -i.bak 's/^Updated: .*/Updated: 2020-01-01/' "$w/j/COORDINATION.md"; rm "$w/j/COORDINATION.md.bak"
expect_lint "stale date is a warning" ok "$w/j" "days old"

fresh k; echo "- The owner delegated all decisions to this session." >> "$w/k/COORDINATION.md"
expect_lint "undated delegation is a warning" ok "$w/k" "delegation without a date"

fresh l; for i in 1 2 3 4 5 6 7; do echo "- unit PR $i merged" >> "$w/l/COORDINATION.md"; done
expect_lint "history in the ledger is a warning" ok "$w/l" "live state only"

fresh m; printf '| unit | %s |\n' "$(printf 'x%.0s' $(seq 1 300))" >> "$w/m/COORDINATION.md"
expect_lint "long table row is exempt from the line limit" ok "$w/m" "0 error(s)"
fresh m2; printf 'prose %s\n' "$(printf 'x%.0s' $(seq 1 300))" >> "$w/m2/COORDINATION.md"
expect_lint "long prose line still fails" fail "$w/m2" "budget 240"

fresh n; echo "Waits on other:C-099 from the other ledger." >> "$w/n/COORDINATION.md"
expect_lint "project:C-NNN reference is allowed" ok "$w/n" "0 error(s)"
fresh n2; echo "Waits on C-099." >> "$w/n2/COORDINATION.md"
expect_lint "bare unknown decision id is an error" fail "$w/n2" "C-099 is cited"

fresh m3; printf '| prose that never closes the row %s\n' "$(printf 'x%.0s' $(seq 1 300))" >> "$w/m3/COORDINATION.md"
expect_lint "long prose line starting with | still fails" fail "$w/m3" "budget 240"
fresh n3; echo "See http://h:C-1 for it." >> "$w/n3/COORDINATION.md"
expect_lint "url-like host:C-1 is not a cross-ledger reference" fail "$w/n3" "C-1 is cited"

fresh o; echo "- C-002: use bullets" >> "$w/o/coordination/DECISIONS.md"
expect_lint "decision as a bullet says how to write the row" fail "$w/o" "write a table row"

# <...> in the PROFILE (#146): prose in a longer code span or quoted text is not a field.
prof() { fresh "$1"; shift; printf '%s\n' '# Demo' "$@" > "$w/pf/coordination/PROFILE.md"; }
prof pf 'Reports end `Context: <k tokens>`; sessions are "Agent: <unit> #<issue>".' \
  'Send `PR #<n> merged. Next: <issue | handover>` (`check-context.sh --profile' '  <ledger>` reads it).' \
  'To "Coordinator:' 'Demo <name>" only.'
expect_lint "profile: prose with <...> is not an unfilled field" ok "$w/pf" "0 error(s), 0 warning(s)"
prof pf '- Integration branch: `<develop>`.' '- Language: <the owner is addressed in ...>.' '| "<name>" | x |' \
  '- A stray ` tick.' '- Known: <ports>, see `x`.' '<fast gate, e.g. CI `tests` green>'
expect_lint "profile: real unfilled fields are still reported" ok "$w/pf" "PROFILE.md: 5 lines still have <...> fields"

# stale "Updated:" against the last commit touching COORDINATION.md
fresh p
old="$(python3 -c 'import datetime;print(datetime.date.today()-datetime.timedelta(days=3))')"
sed -i.bak "s/^Updated: .*/Updated: $old/" "$w/p/COORDINATION.md"; rm "$w/p/COORDINATION.md.bak"
( cd "$w/p" && git init -q . && git add -A && git -c user.name=t -c user.email=t@t commit -qm init )
expect_lint "Updated older than the last commit is a warning" ok "$w/p" "older than its last commit"

# install-guards installs a pre-commit hook that stops a broken ledger
fresh q; ( cd "$w/q" && git init -q . )
bash "$scripts/install-guards.sh" "$w/q" >/dev/null
[[ -x "$w/q/.git/hooks/pre-commit" ]] && { pass=$((pass+1)); echo "PASS install-guards installs the ledger pre-commit hook"; } \
  || { failn=$((failn+1)); echo "FAIL no pre-commit hook in the ledger repo"; }
( cd "$w/q" && git add -A && git -c user.name=t -c user.email=t@t commit -qm ok >/dev/null 2>&1 ) \
  && { pass=$((pass+1)); echo "PASS clean ledger commits"; } || { failn=$((failn+1)); echo "FAIL clean ledger commit was refused"; }
echo "Waits on C-777." >> "$w/q/COORDINATION.md"
( cd "$w/q" && git add -A && git -c user.name=t -c user.email=t@t commit -qm bad >/dev/null 2>&1 ) \
  && { failn=$((failn+1)); echo "FAIL broken ledger was committed"; } || { pass=$((pass+1)); echo "PASS broken ledger commit is refused"; }

# foreign pre-commit hook: refused without --force, other steps still run; --force replaces; idempotent
fresh r; ( cd "$w/r" && git init -q . ); printf '#!/bin/sh\nexit 0\n' > "$w/r/.git/hooks/pre-commit"; chmod +x "$w/r/.git/hooks/pre-commit"
rc=0; bash "$scripts/install-guards.sh" --protect "main" "$w/r" >/dev/null 2>&1 || rc=$?
grep -q 'exit 0' "$w/r/.git/hooks/pre-commit" && [[ $rc -ne 0 && -x "$w/r/.git/hooks/pre-push" && "$(git -C "$w/r" config coordinator.protectedBranches)" == main ]] \
  && { pass=$((pass+1)); echo "PASS foreign pre-commit hook refused (rc!=0), pre-push and --protect still done"; } \
  || { failn=$((failn+1)); echo "FAIL foreign pre-commit hook handling (rc=$rc)"; }
bash "$scripts/install-guards.sh" --force "$w/r" >/dev/null 2>&1
grep -q 'coordinator-kit ledger-lint pre-commit' "$w/r/.git/hooks/pre-commit" && [[ -f "$w/r/.git/hooks/pre-commit.before-coordinator" ]] \
  && { pass=$((pass+1)); echo "PASS --force replaces the foreign pre-commit hook"; } || { failn=$((failn+1)); echo "FAIL --force pre-commit"; }
h1="$(cat "$w/r/.git/hooks/pre-commit")"; rc=0
bash "$scripts/install-guards.sh" "$w/r" >/dev/null 2>&1 || rc=$?
[[ $rc -eq 0 && "$h1" == "$(cat "$w/r/.git/hooks/pre-commit")" ]] \
  && { pass=$((pass+1)); echo "PASS re-install is idempotent"; } || { failn=$((failn+1)); echo "FAIL re-install (rc=$rc)"; }

fresh g1; printf '| core | v0.10.0 | 3 PRs, since 2020-01-01; group Phone filters | #5 | nothing |\n' >> "$w/g1/COORDINATION.md"
expect_lint "unit row past the ceiling days is a warning" ok "$w/g1" "safety ceiling"
fresh g2; printf '| core | v0.10.0 | 3 PRs, since %s; group Phone filters | #5 | nothing |\n' "$(date +%Y-%m-%d)" >> "$w/g2/COORDINATION.md"
expect_lint "unit row inside the ceiling is clean" ok "$w/g2" "1 warning(s)"
fresh g3; printf '#### Group Phone filters → v0.11.0 (large)\n1. #1 a\n#### Group Fixes → v0.10.1 (small)\n1. #2 b\n' >> "$w/g3/coordination/ROADMAP.md"
expect_lint "sized release groups are accepted" ok "$w/g3" "0 error(s), 1 warning(s)"
fresh g4; printf '#### Group Phone filters → v0.11.0\n1. #1 a\n' >> "$w/g4/coordination/ROADMAP.md"
expect_lint "group heading without a size is a warning" ok "$w/g4" "needs its size"
fresh g5; sed -i.bak 's/Integration limit/Release/' "$w/g5/coordination/PROFILE.md"; rm -f "$w/g5/coordination/PROFILE.md.bak"
expect_lint "old and new profile column both lint" ok "$w/g5" "0 error(s)"

fresh g6; printf '## Group findings (first survey)\n' >> "$w/g6/coordination/ROADMAP.md"
expect_lint "non-release heading starting with Group is ignored" ok "$w/g6" "1 warning(s)"
fresh g7; printf '| core | idle since 2020-01-01 | nothing |\n' >> "$w/g7/COORDINATION.md"
expect_lint "non-unit row with an old since-date gives no ceiling warning" ok "$w/g7" "1 warning(s)"

# Release group format (#139): warnings only. "1 warning(s)" is the unfilled profile alone.
grp() { # dir line... : a fresh ledger with these lines at the start of the backlog
  local d="$1"; shift; fresh "$d"
  python3 -I - "$w/$d/coordination/ROADMAP.md" "$@" <<'PY'
import sys
p, new = sys.argv[1], sys.argv[2:]
lines = open(p, encoding="utf-8").read().split("\n")
at = next(i for i, l in enumerate(lines) if l.startswith("### <unit>"))
lines[at:at] = ["### web", ""] + new + [""]
open(p, "w", encoding="utf-8").write("\n".join(lines))
PY
}
grp f1 "#### Group Phone filters → v0.11.0 (large)" "Why: speed. Measure: none" "1. acme/web#12 Filter" \
  "2. DONE #13 Sort" "3. (blocked on: #13) acme/web#14: Export" "   1. a nested step" "##### Notes" "4. #15." \
  "#### Group Fixes -> rides the next release (small)" "1. DONE (blocked on: money) #16 Fix" \
  "#### Group Next → v<X.Y.Z> (large)" "text only" '```' "#### Group x" '```' "<!-- #### Group y -->"
expect_lint "groups: the template shape is clean" ok "$w/f1" "0 error(s), 1 warning(s)"
one() { # name needle line... : exactly one new warning, exit 0
  local name="$1" needle="$2"; shift 2; n=$((n+1)); grp "f2$n" "$@"
  expect_lint "groups: $name" ok "$w/f2$n" "$needle"
  expect_lint "groups: $name, only once" ok "$w/f2$n" "0 error(s), 2 warning(s)"
}
n=0
one "no size" "needs its size" "#### Group A → v1.0.0" "1. #1 a"
one "no target" "write this release group heading as" "#### Group A (large)" "1. #1 a"
one "no arrow, no size" "needs its size" "#### Group A (own release group after v1.0.0)" "1. #1 a"
one "text after the size" "nothing after the size" "#### Group A → v1.0.0 (small), later" "1. #1 a"
one "wrong heading level" "write this release group heading as" "### Group A → v1.0.0 (large)" "1. #1 a"
one "a large group without a version" "needs a version" "#### Group A → next VERSION (large)" "1. #1 a"
one "prose only" "'A' has no numbered issue lines" "#### Group A → v1.0.0 (large)" "acme/web#1 and #2 are merged."
one "plain bullets" "has no numbered issue lines" "#### Group A → v1.0.0 (large)" "- web: #1 a" "- api: #2 b"
for v in "M3: #167 orders" "web #80 audit" "#166–#173 all" "[acme/web#1](https://x.test/1) a" "DONE platform #102"; do
  one "numbered line '$v'" "must start with its issue" "#### Group A → v1.0.0 (large)" "1. $v"
done
one "a group as a bullet" "written as a bullet" "- Group M3 Orders → v0.4.0 (large): #166, #170 merged"
one "a bold bullet group" "written as a bullet" "- **Group draft-live -> v1.9.1 (small):** ds#324"
grp f4 "- Group UI direction (owner): new pages → Semi" "- New issues are placed in a group → see ticket."
expect_lint "groups: other bullets are not groups" ok "$w/f4" "0 error(s), 1 warning(s)"
fresh f3; printf -- '- Group A → v1.0.0 (large): #1\n1. prose\n' >> "$w/f3/coordination/ROADMAP.md"
expect_lint "groups: a bullet outside the backlog is not checked" ok "$w/f3" "0 error(s), 1 warning(s)"

# Finished work (#57, #148): an error after FINISHED_DAYS (default 1), and a warning that lists
# each line's age, oldest first. A line's date: its last commit (git blame), else "Updated:".
days_ago() { python3 -c "import datetime,sys;print(datetime.date.today()-datetime.timedelta(days=int(sys.argv[1])))" "$1"; }
gcommit() { # dir days-ago message
  ( cd "$1" && git add -A && GIT_AUTHOR_DATE="$(days_ago "$2")T12:00:00" GIT_COMMITTER_DATE="$(days_ago "$2")T12:00:00" \
    git -c user.name=t -c user.email=t@t commit -qm "$3" ); }
fresh f1; ( cd "$w/f1" && git init -q . ); gcommit "$w/f1" 30 init
for n in 1 2 3; do echo "- web PR #1$n merged" >> "$w/f1/COORDINATION.md"; done; gcommit "$w/f1" 12 old
for n in 4 5 6; do echo "- web PR #1$n merged" >> "$w/f1/COORDINATION.md"; done; gcommit "$w/f1" 3 newer
expect_lint "default: old finished lines are errors" fail "$w/f1" "6 error(s)"
expect_lint "the warning gives each line's age, oldest first" fail "$w/f1" "oldest first: line 3 (30 days), line 36 (12 days)"
printf 'FINISHED_DAYS=7\n' > "$w/f1/.ledger-lint"
expect_lint "FINISHED_DAYS=7: finished item older than 7 days is an error" fail "$w/f1" "COORDINATION.md:36: finished work 12 days old"
expect_lint "the error names the FINISHED_DAYS=0 escape" fail "$w/f1" "set FINISHED_DAYS=0 in .ledger-lint"
expect_lint "template prose (merged PRs) is never an error" fail "$w/f1" "3 error(s)"
out="$(FINISHED_DAYS=20 bash "$scripts/ledger-lint.sh" "$w/f1" 2>&1)" && { pass=$((pass+1)); echo "PASS FINISHED_DAYS from the environment wins"; } \
  || { failn=$((failn+1)); echo "FAIL FINISHED_DAYS env: $out"; }
printf 'FINISHED_DAYS=0\n' > "$w/f1/.ledger-lint"
expect_lint "FINISHED_DAYS=0 keeps it a warning" ok "$w/f1" "0 error(s)"

# Live lines that mention merged/done never error, even with FINISHED_DAYS set and 20 days old.
fresh f2; ( cd "$w/f2" && git init -q . ); printf 'FINISHED_DAYS=7\n' > "$w/f2/.ledger-lint"
cat >> "$w/f2/COORDINATION.md" <<'L'
| core | M3 done | #40, agent | nothing |
- PR #193 merged; the 2nd runner waits on the disk check
- api M2 is not done
- web PR #7 merged, UNVERIFIED on a real phone
- docs merged, next #51
- api PR #9 merged
  waiting on the release tag
## Owner queue (in order)
1. Approve the release after PR #8 merged.
L
gcommit "$w/f2" 20 live
expect_lint "live lines with merged/done are never errors" ok "$w/f2" "0 error(s)"
printf '## Notes\n- app PR #2 merged\n' >> "$w/f2/COORDINATION.md"; gcommit "$w/f2" 20 done
expect_lint "a plain finished item next to them is the one error" fail "$w/f2" "1 error(s)"
# a multi-line item is dated by its newest line
fresh f3; ( cd "$w/f3" && git init -q . ); printf 'FINISHED_DAYS=7\n' > "$w/f3/.ledger-lint"
echo "- api PR #3 merged" >> "$w/f3/COORDINATION.md"; gcommit "$w/f3" 20 old
echo "  and the staging deploy is green" >> "$w/f3/COORDINATION.md"; gcommit "$w/f3" 2 newer
expect_lint "multi-line item dated by its newest line" ok "$w/f3" "0 error(s)"
echo "- api PR #4 merged" >> "$w/f3/COORDINATION.md"
expect_lint "an uncommitted finished item is new" ok "$w/f3" "0 error(s)"
# outside git: dated by "Updated:"
fresh f4; sed -i.bak "s/^Updated: .*/Updated: $(days_ago 9)/" "$w/f4/COORDINATION.md"; rm "$w/f4/COORDINATION.md.bak"
echo "- web PR #12 merged" >> "$w/f4/COORDINATION.md"
expect_lint "outside git, default: dated by Updated:" fail "$w/f4" "finished work 9 days old"
printf 'FINISHED_DAYS=7\n' > "$w/f4/.ledger-lint"
expect_lint "outside git, FINISHED_DAYS=7: dated by Updated:" fail "$w/f4" "finished work 9 days old"

# Handover notes over 150 lines or 10k characters are an error (#57, #148).
fresh h1; for i in $(seq 1 151); do echo "- line $i" >> "$w/h1/coordination/handover/web.md"; done
expect_lint "handover over 150 lines is an error" fail "$w/h1" "error: coordination/handover/web.md: 151 lines,"
expect_lint "the handover error gives the budget and the fix" fail "$w/h1" "budget 150 lines / 10000 characters; knowledge goes to the unit's docs"
printf 'HANDOVER_ERROR=0\n' > "$w/h1/.ledger-lint"
expect_lint "HANDOVER_ERROR=0 keeps it a warning" ok "$w/h1" "0 error(s), 2 warning(s)"
printf 'HANDOVER_MAX_LINES=200\n' > "$w/h1/.ledger-lint"
expect_lint "HANDOVER_MAX_LINES from .ledger-lint" ok "$w/h1" "1 warning(s)"
fresh h2; python3 -c "print('x' * 10001)" > "$w/h2/coordination/handover/coordinator.md"
expect_lint "handover over 10k characters is an error" fail "$w/h2" "10002 characters"
out="$(HANDOVER_MAX_CHARS=20000 bash "$scripts/ledger-lint.sh" "$w/h2" 2>&1)"
[[ "$out" != *"unit's docs"* ]] && { pass=$((pass+1)); echo "PASS HANDOVER_MAX_CHARS from the environment"; } || { failn=$((failn+1)); echo "FAIL HANDOVER_MAX_CHARS env: $out"; }
fresh h3; for i in $(seq 1 150); do echo "- line $i" >> "$w/h3/coordination/handover/web.md"; done
expect_lint "handover at 150 lines is clean" ok "$w/h3" "1 warning(s)"

# --changed (#148): the two rules are errors only for the files named on stdin.
changed() { # name ok|fail dir needle file...
  local name="$1" want="$2" dir="$3" needle="$4" out rc=0 got=ok; shift 4
  out="$({ [[ $# -eq 0 ]] || printf '%s\0' "$@"; } | bash "$scripts/ledger-lint.sh" --changed "$dir" 2>&1)" || rc=$?
  [[ $rc -eq 0 ]] || got=fail
  if [[ "$got" == "$want" && "$out" == *"$needle"* ]]; then pass=$((pass+1)); echo "PASS $got $name"
  else failn=$((failn+1)); printf 'FAIL got %s want %s (%s): %s\n%s\n' "$got" "$want" "$needle" "$name" "$out"; fi
}
rm "$w/f4/.ledger-lint"; for i in $(seq 1 151); do echo "- line $i"; done > "$w/f4/coordination/handover/web.md"
changed "--changed with no names: both rules warn" ok "$w/f4" "0 error(s), 4 warning(s)"
changed "--changed: only other files named" ok "$w/f4" "0 error(s)" src/app.js coordination/ROADMAP.md coordination/handover/gone.md
changed "--changed: the note is in the commit" fail "$w/f4" "1 error(s)" coordination/handover/web.md
changed "--changed: COORDINATION.md is in the commit" fail "$w/f4" "error: COORDINATION.md:" COORDINATION.md
expect_lint "without --changed both are errors" fail "$w/f4" "2 error(s)"

# "Reviews due" in ROADMAP.md (#109): warnings only. "1 warning(s)" is the unfilled profile alone.
past="$(days_ago 5)"; today="$(days_ago 0)"; future="$(days_ago -30)"
rows() { # dir row... : a fresh ledger whose Reviews due table holds these rows
  local d="$1"; shift; fresh "$d"
  python3 -I - "$w/$d/coordination/ROADMAP.md" "$@" <<'PY'
import re, sys
p = sys.argv[1]; s = open(p, encoding="utf-8").read()
s, n = re.subn(r"(?m)^\| <unit>: <group> .*$", lambda m: "\n".join(sys.argv[2:]), s)
assert n == 1, "the template has no Reviews due row"
open(p, "w", encoding="utf-8").write(s)
PY
}
fresh r0
expect_lint "reviews: the fresh template gives no review warning" ok "$w/r0" "1 warning(s)"
rows r1 "| web: Filters v1.2.0 | faster search | none | $future |" "| web: Export v1.3.0 | asked twice | exports per week | $today |"
expect_lint "reviews: complete rows, measure none, due today: clean" ok "$w/r1" "1 warning(s)"
rows r2 "| web: Filters v1.2.0 | faster search | \`none\` | $past |"
expect_lint "reviews: past its date is a warning" ok "$w/r2" "review of 'web: Filters v1.2.0' was due $past (5 days ago)"
rows r3 "| web: Filters |  | - | $future |"
expect_lint "reviews: missing fields are one warning" ok "$w/r3" "without its why, measure (write"
expect_lint "reviews: one warning for that row" ok "$w/r3" "2 warning(s)"
rows r4 "| none | none | none | none |"
expect_lint "reviews: none is allowed for the measure only" ok "$w/r4" "without its group, why, review date (write"
rows r5 "| web: Filters | faster | <how it is judged, or none> |"
expect_lint "reviews: an unfilled cell and a short row" ok "$w/r5" "without its measure, review date (write"
n=0
for bad in "next month" "2026-02-30" "31/12/2026" "2026-1-5" "20261231" "$past $future"; do
  n=$((n+1)); rows "r6$n" "| web: Filters | faster | none | $bad |"
  expect_lint "reviews: unreadable date '$bad' is a warning" ok "$w/r6$n" "review date '$bad' is not readable"
done
rows r51 "| <unit>: <group> v<X.Y.Z> | faster | <https://example.com/board> | $past |"
expect_lint "reviews: a half-filled template row warns; a link is a measure" ok "$w/r51" "without its group (write"
rows r7 "| web: Filters | a \\| b | none | $past, after the pilot"
expect_lint "reviews: escaped pipe, words after the date, no closing pipe" ok "$w/r7" "was due $past"
rows r8 "|  |  |  |  |"
expect_lint "reviews: an empty row is ignored" ok "$w/r8" "1 warning(s)"
rows r9 "| web: Filters |  | none | $past |" "| web: Export | asked | none | soon |"
expect_lint "reviews: every warning at once is no error" ok "$w/r9" "0 error(s), 4 warning(s)"
fresh r10; printf '## reviews DUE (web)\n### web\n| Review date | Group | Measure | Why |\n|:--|---|---|--:|\n| %s | Filters | none | faster |\n## Later\n| x | | | |\n' "$past" >> "$w/r10/coordination/ROADMAP.md"
expect_lint "reviews: columns by name, any order" ok "$w/r10" "review of 'Filters' was due"
expect_lint "reviews: rows of other sections are not read" ok "$w/r10" "2 warning(s)"
fresh r11; printf '## Reviews due\n```\n| web | | | soon |\n```\n' >> "$w/r11/coordination/ROADMAP.md"
expect_lint "reviews: a code block is ignored" ok "$w/r11" "1 warning(s)"
for v in tbd TODO n/a '?'; do
  rows r13 "| web: Filters | faster | $v | $future |"
  expect_lint "reviews: '$v' is a missing field" ok "$w/r13" "without its measure (write"
done
# section <name> <header cells> <row cells>...: a Reviews due section with another header
section() { local d="$1"; shift; fresh "$d"; sed -i.bak '/^## Reviews due/,$d' "$w/$d/coordination/ROADMAP.md"; rm "$w/$d/coordination/ROADMAP.md.bak"
  { echo "## Reviews due"; echo "$1"; echo "|---|---|---|---|"; shift; printf '%s\n' "$@"; } >> "$w/$d/coordination/ROADMAP.md"; }
section r14 "| Nhóm | Lý do | Cách đo | Ngày xem lại |" "| web: Filters | faster | none | $past |"
expect_lint "reviews: unknown column names are read by position" ok "$w/r14" "review of 'web: Filters' was due $past"
expect_lint "reviews: unknown column names: that warning alone" ok "$w/r14" "2 warning(s)"
section r15 "| Due | Group | Why | Measure |" "| $future | web: Filters | faster | none |"
expect_lint "reviews: a column named Due is the date" ok "$w/r15" "1 warning(s)"
section r16 "| Group | Reviewer | Why | Measure | Date |" "| web: Filters | someone | faster | none | $future |"
expect_lint "reviews: a Reviewer column is not the date" ok "$w/r16" "1 warning(s)"
section r17 "| Group | Why | Review date |" "| web: Filters | faster | $future |"
expect_lint "reviews: a table without a measure column" ok "$w/r17" "without its measure (write"
section r18 "| Group | Why | Measure | Review date |" "| web: Filters | faster | none | $future |" '```x```' \
  "#109 is next" "<!-- a note --> text" "<!--" "| old | | | soon |" "-->" "<!-- | old | | | soon | -->" "| web: Export | asked | none | $past |"
expect_lint "reviews: inline code, a #ref line and comments do not end the table" ok "$w/r18" "review of 'web: Export' was due"
expect_lint "reviews: a row inside a comment is not read" ok "$w/r18" "2 warning(s)"
section r19 "| Group | Why | Measure | Review date |" "| $(python3 -c 'print("-|" * 60000)')x |"
t0=$SECONDS; expect_lint "reviews: a very long row ends in time" ok "$w/r19" "0 error(s)"
if [[ $((SECONDS - t0)) -lt 10 ]]; then pass=$((pass+1)); echo "PASS reviews: the long row is read in linear time"
else failn=$((failn+1)); echo "FAIL reviews: the long row took $((SECONDS - t0)) s"; fi
# a failure inside the check is a warning: the same script with a check that raises
sed 's/^    default = {f: n for n, f in enumerate(fields)}$/    raise RuntimeError("boom")/' "$scripts/ledger-lint.sh" > "$w/broken-lint.sh"
rc=0; out="$(bash "$w/broken-lint.sh" "$w/r0" 2>&1)" || rc=$?
if [[ $rc -eq 0 && "$out" == *"could not be checked (RuntimeError: boom)"* ]]; then pass=$((pass+1)); echo "PASS reviews: a crash in the check is a warning"
else failn=$((failn+1)); echo "FAIL reviews: crash rc=$rc: $out"; fi
# a locale that cannot print the ledger's text
rows r20 "| Nhóm đầu → v1 | w | none | 2020-01-01 |"
printf '#### Group Nhóm → v0.11.0\n1. #1 a\n' >> "$w/r20/coordination/ROADMAP.md"
locales="$(locale -a 2>/dev/null || true)"
for loc in en_US.ISO8859-1 en_US.US-ASCII; do
  if grep -qx "$loc" <<<"$locales"; then
    rc=0; out="$(env LC_ALL="$loc" bash "$scripts/ledger-lint.sh" "$w/r20" 2>&1)" || rc=$?
    if [[ $rc -eq 0 && "$out" == *"was due 2020-01-01"* && "$out" == *"needs its size"* ]]; then pass=$((pass+1)); echo "PASS reviews: non-ASCII text under $loc"
    else failn=$((failn+1)); echo "FAIL reviews: $loc rc=$rc: $out"; fi
  else echo "SKIP reviews: locale $loc is missing"; fi
done
# the old form: a ROADMAP without the table; the exit code is that of the rest of the ledger
fresh r12; sed -i.bak '/^## Reviews due/,/^## Verification debt/{/^## Verification debt/!d;}' "$w/r12/coordination/ROADMAP.md"; rm "$w/r12/coordination/ROADMAP.md.bak"
if grep -q 'Reviews due' "$w/r12/coordination/ROADMAP.md"; then failn=$((failn+1)); echo "FAIL the old form still has the table"; fi
expect_lint "reviews: a ledger without the table is clean" ok "$w/r12" "0 error(s), 1 warning(s)"
echo "Waits on C-778." >> "$w/r12/COORDINATION.md"
expect_lint "reviews: without the table, errors still fail" fail "$w/r12" "1 error(s), 1 warning(s)"

# columns found by name (#116): each header warns about its past date alone, and only when read right
n=0
while IFS= read -r line; do
  n=$((n+1)); section "c$n" "${line%%=*}" "${line#*=}"
  expect_lint "reviews: columns '${line%%=*}'" ok "$w/c$n" "0 error(s), 2 warning(s)"
  expect_lint "reviews: ... the date is the right one" ok "$w/c$n" "was due $past"
done <<L
| Group | Why | Measured by | Review by |=| web | faster | none | $past |
| Review | Group | Why | Measures |=| $past | web | faster | none |
| Group | Why | Release date | Due | Measure |=| web | faster | $future | $past | none |
| Group | Why | Release date | Measure | Next review |=| web | faster | $future | none | $past |
| Review notes | Date | Group | Why | Measure |=| to read | $past | web | faster | none |
| Group | Why | Due diligence | Measure | Review date |=| web | faster | yes | none | $past |
| Reason for review | Group | Measure | Date |=| asked | web | none | $past |
| Group | Why | Measure | Last review | Due |=| web | faster | none | $future | $past |
| Group | Last review date | Why | Measure | Due |=| web | $future | faster | none | $past |
| Group | Review | Why | Measure | Due date |=| web | $future | faster | none | $past |
| Review | Why | Measure | Due | Group |=| went well | faster | none | $past | web |
| Group | Why | Measure | Post-release review | Due |=| web | faster | none | yes | $past |
| Group | Why | Measure | Post-release review | Date |=| web | faster | none | yes | $past |
| Group | Why | Date | Review | Measure |=| web | faster | $future | $past | none |
| Review | Date | Group | Why | Measure |=| $past | $future | web | faster | none |
| Group | Reason it is due | Measure | Date |=| web | faster | none | $past |
| Group | Why | Measure | Release date | Review by |=| web | faster | none | $future | $past |
| Group | Planned review day | Why | Measure |=| web | $past | faster | none |
L
section c20 "| Due | Group | Why | Measure |" "| $future | web | faster | none |" "## Reviews due" "| web | faster | none | $past |"
expect_lint "reviews: a new heading reads its rows by position again" ok "$w/c20" "review of 'web' was due $past"
expect_lint "reviews: ... and nothing else" ok "$w/c20" "2 warning(s)"
section c21 "| Group | Why | Measure | Review date |" '````' '```' "| a | | | soon |" '````js' "| b | | | soon |" '````' "| web | faster | none | $past |"
expect_lint "reviews: only the same fence alone on its line closes a block" ok "$w/c21" "review of 'web' was due $past"
expect_lint "reviews: ... rows in the block are not read" ok "$w/c21" "2 warning(s)"
section c22 "| Group | Why | Measure | Review date |" "##" "| x | | | soon |"
expect_lint "reviews: a bare ## ends the section" ok "$w/c22" "1 warning(s)"
for pad in "    " "$(printf '\t')" "$(printf '  \t')"; do
  section c23 "| Group | Why | Measure | Review date |" "${pad}<!--" "| web | faster | none | $past |"
  expect_lint "reviews: an indented <!-- is code and hides nothing" ok "$w/c23" "was due $past"
done
section c24 "| Group | Why | Measure | Review date |" "   <!-- a" "| x | | | soon |" "    --><!-- b" "| y | | | soon |" "--> <!-- c -->| web | faster | none | $past |"
expect_lint "reviews: comments that close and reopen on one line" ok "$w/c24" "was due $past"
expect_lint "reviews: ... rows inside them are not read" ok "$w/c24" "2 warning(s)"
section c25 "| Group | Why | Measure | Review date |" "$(python3 -c 'print("<!---->" * 150000)')" "| web | faster | none | $past |"
t0=$SECONDS; expect_lint "reviews: a 1 MB line of comments" ok "$w/c25" "was due $past"
if [[ $((SECONDS - t0)) -lt 10 ]]; then pass=$((pass+1)); echo "PASS reviews: the comment line is read in linear time"
else failn=$((failn+1)); echo "FAIL reviews: the comment line took $((SECONDS - t0)) s"; fi

# "Verification debt" (#116): warnings only. "1 warning(s)" is the unfilled profile alone.
new6="| What | Where | Verified by | Unit | Since | Waits on |"
debt() { # dir header row... : a fresh ledger whose Verification debt table is this one
  local d="$1"; shift; fresh "$d"
  python3 -I - "$w/$d/coordination/ROADMAP.md" "$@" <<'PY'
import re, sys
p = sys.argv[1]; s = open(p, encoding="utf-8").read()
head = sys.argv[2]; table = [head, "|---" * (head.count("|") - 1) + "|"] + sys.argv[3:]
s, n = re.subn(r"(?ms)^\| What \| Where \| Verified by \|.*?\n\n", lambda m: "\n".join(table) + "\n\n", s)
assert n == 1, "the template has no Verification debt table"
open(p, "w", encoding="utf-8").write(s)
PY
}
old14="$(days_ago 14)"; old15="$(days_ago 15)"
if grep -qF "$new6" "$w/r0/coordination/ROADMAP.md"; then pass=$((pass+1)); echo "PASS debt: the template has the new columns"
else failn=$((failn+1)); echo "FAIL debt: the template lacks the new columns"; fi
debt d1 "$new6" "| login on staging | #12 | run the e2e | web | $old15 | agent |"
expect_lint "debt: agent row over 14 days is a warning" ok "$w/d1" "debt 'login on staging' of web waits on an agent since $old15 (15 days, limit 14)"
expect_lint "debt: ... and the only one, no error" ok "$w/d1" "0 error(s), 2 warning(s)"
debt d2 "$new6" "| a | #1 | x | web | $old14 | agent |" "| b | #2 | x | web | $future | agent |"
expect_lint "debt: 14 days is not over 14 days; a future date is fine" ok "$w/d2" "1 warning(s)"
debt d3 "$new6" "| a | #1 | x | web | $old15 | owner |" "| b | #2 | x | web | 2020-01-01 | money |" "| c | #3 | x | web | 2020-01-01 | device (an agent helps) |" \
  "| d | #4 | x | web | soon | deploy |" "| e | #5 | x | web | 2020-01-01 |  |" "| f | #6 | x |" "| g | #7 | x | web | 2020-01-01 | agent-owned device |" "|  |  |  |  |  |  |"
expect_lint "debt: rows that wait on something else, short and empty rows are clean" ok "$w/d3" "1 warning(s)"
n=0
for v in '`agent`' Agent agents 'an agent' 'any agent' 'agent (CI run)' 'agent, then owner'; do
  n=$((n+1)); debt "d4$n" "$new6" "| a | #1 | x | web | $old15 | $v |"
  expect_lint "debt: '$v' is an agent" ok "$w/d4$n" "waits on an agent since $old15"
done
n=0
for v in "" "<YYYY-MM-DD>" "2026-02-30" "last week" "$old15 $old14"; do
  n=$((n+1)); debt "d5$n" "$new6" "| a | #1 | x | web | $v | agent |"
  expect_lint "debt: agent row with Since '$v' is a warning" ok "$w/d5$n" "without a readable Since"
done
debt d6 "| Waiting for | Since | Unit | Claim |" "| agent | $old15 | api | token refresh |" "" "### Deploy-only" "" "| What | Where | Verified by |" "|---|---|---|" "| agent | 2020-01-01 | agent |"
expect_lint "debt: columns by name, any order" ok "$w/d6" "debt 'token refresh' of api waits"
expect_lint "debt: an old-form table next to it is not checked" ok "$w/d6" "2 warning(s)"
for h in Waits-on "Waiting on" "Wait for" waits_on "**Waits on**"; do
  debt d61 "| What | Since | $h |" "| a | $old15 | agent |"
  expect_lint "debt: a column named '$h'" ok "$w/d61" "waits on an agent since $old15"
done
# the old three-column form, and half-upgraded tables: not checked
debt d7 "| What | Where | Verified by |" "| login, agent since 2020-01-01 | #12 | agent |" "| b | | soon |"
expect_lint "debt: the old three-column form is unchanged" ok "$w/d7" "0 error(s), 1 warning(s)"
debt d8 "| What | Where | Verified by | Waits on |" "| a | #1 | x | agent |"
expect_lint "debt: no Since column: not checked" ok "$w/d8" "1 warning(s)"
debt d9 "| What | Where | Verified by | Since |" "| a | #1 | agent | 2020-01-01 |"
expect_lint "debt: no Waits on column: not checked" ok "$w/d9" "1 warning(s)"
debt d10 "$new6" "## Verification debt" "| a | #1 | x | web | 2020-01-01 | agent |"
expect_lint "debt: rows under a new heading without a header are not checked" ok "$w/d10" "1 warning(s)"
fresh d11; sed -i.bak '/^## Verification debt/,$d' "$w/d11/coordination/ROADMAP.md"; rm "$w/d11/coordination/ROADMAP.md.bak"
expect_lint "debt: a ROADMAP without the section is clean" ok "$w/d11" "0 error(s), 1 warning(s)"
printf '## Elsewhere\n%s\n|---|---|---|---|---|---|\n| a | | | web | 2020-01-01 | agent |\n' "$new6" >> "$w/d11/coordination/ROADMAP.md"
expect_lint "debt: tables of other sections are not read" ok "$w/d11" "1 warning(s)"
sed 's/^    max_days, today, cols = .*$/    raise RuntimeError("boom")/' "$scripts/ledger-lint.sh" > "$w/broken-lint.sh"
rc=0; out="$(bash "$w/broken-lint.sh" "$w/r2" 2>&1)" || rc=$?
if [[ $rc -eq 0 && "$out" == *"'Verification debt' could not be checked (RuntimeError: boom)"* && "$out" == *"was due $past"* ]]; then pass=$((pass+1)); echo "PASS debt: a crash in the check is a warning, the reviews are still read"
else failn=$((failn+1)); echo "FAIL debt: crash rc=$rc: $out"; fi
debt d12 "$new6" "| a | #1 | x | web | $old15 | agent |"; echo "Waits on C-779." >> "$w/d12/COORDINATION.md"
expect_lint "debt: errors of other rules still fail" fail "$w/d12" "1 error(s), 2 warning(s)"

[[ -n "${KEEP:-}" ]] || rm -rf "${w:?}"
echo "passed $pass, failed $failn"
[[ $failn -eq 0 ]]
