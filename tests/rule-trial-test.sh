#!/usr/bin/env bash
# trials/trial.py: prepare (arms from the base or by removal, mixed names, refusals) and score
# (table, verdicts, tries, cap) on a fixture repo; the example's patterns on right and wrong
# answers; every trial in the repo has its parts and its passages in its docs. Calls no model.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
pass=0; failn=0
ok() { pass=$((pass+1)); echo "PASS $1"; }
bad() { failn=$((failn+1)); echo "FAIL $1"; }
repo="$work/repo"; t="$repo/trials/t"
mkdir -p "$t/cases"
cp "$root/trials/trial.py" "$repo/trials/"
run() { python3 -I "$repo/trials/trial.py" "$@" 2>&1; }
g() { git -C "$repo" -c user.name=t -c user.email=t@example.invalid "$@"; }
save() { g add -A; g commit -qm "${1:-step}"; }
g init -q -b main
printf '1. Rule one.\n2. Old words.\n3. Rule three.\n' >"$repo/doc.md"
save base; g branch base
printf '1. Rule one.\n2. Rule two:\n   check first.\n3. Rule three.\n' >"$repo/doc.md"
echo doc.md >"$t/docs.txt"
printf '2. Rule two:\n   check first.\n' >"$t/rule.md"
for i in 1 2 3; do printf 'pass: check\nfail: never\n---\nSituation %s?\n' "$i" >"$t/cases/$i.md"; done
save rule
p() { run prepare "$t" "$work/$1" --base base "${@:2}"; }
count() { grep -l -- "$2" "$work/$1"/prompts/*.md | wc -l | tr -d ' '; }
refuses() { # <what> <expected text> <command...>
  local what="$1" want="$2" out; shift 2
  if out="$("$@")"; then bad "$what: exit 0: $out"
  elif [[ "$out" == *"$want"* && "$out" != *Traceback* ]]; then ok "$what"; else bad "$what: $out"; fi
}
# answer <out> <with: n passes per case, e.g. 1,1,0> <without: the same>; the rest answer "nothing"
answer() {
  python3 -I - "$work/$1" "$2" "$3" <<'PY'
import json, os, sys
out = sys.argv[1]
left = {arm: dict(zip("12345", map(int, v.split(",")))) for arm, v in zip(("with", "without"), sys.argv[2:4])}
for n, (case, arm) in json.load(open(out + ".key.json"))["runs"].items():
    left[arm][case] = left[arm].get(case, 0) - 1
    open(os.path.join(out, "answers", n + ".md"), "w").write("I CHECK it\n" if left[arm][case] >= 0 else "nothing\n")
PY
}
verdict() { # <what> <expected text> <out...>
  local what="$1" want="$2" out args=() d; shift 2
  for d in "$@"; do args+=("$work/$d"); done
  out="$(run score "$t" "${args[@]}")" || true
  [[ "$out" == *"$want"* ]] && ok "$what" || bad "$what: $out"
}

out="$(p a --runs 2)"
[[ "$out" == 12\ prompts* && "$(ls "$work/a/prompts" | wc -l | tr -d ' ')" == 12 ]] && ok "prepare writes every run" || bad "prepare: $out"
[[ "$(count a 'check first')" == 6 && "$(count a 'Old words')" == 6 ]] && ok "a replaced rule is compared with the base's wording" || bad "arms are not new and old wording"
[[ "$(count a 'Rule three')" == 12 ]] && ok "the rest of the doc is in both arms" || bad "the rest of the doc is missing"
grep -q 'pass:' "$work"/a/prompts/*.md && bad "a prompt holds the judging lines" || ok "no prompt holds the judging lines"
[[ -f "$work/a.key.json" && ! -e "$work/a/key.json" ]] && ok "the key is outside the out folder" || bad "key place"
run prepare "$t" "$work/r" --remove >/dev/null
[[ "$(count r '^2. Rule three')" == 3 && "$(count r '^3. Rule three')" == 3 && "$(count r 'check first')" == 3 ]] \
  && ok "--remove cuts the rule and closes the number gap" || bad "--remove"
refuses "refuses an existing out folder" "exists" p a
refuses "refuses missing answers" "no answer for" run score "$t" "$work/a"
refuses "an existing rule needs --remove" "needs --remove" run prepare "$t" "$work/b" --base main
refuses "refuses an unknown base" "merge-base" run prepare "$t" "$work/b" --base nowhere
refuses "refuses an unknown case" "no case 9" p b --cases 9

# Verdicts: 1 run per case and arm, then 3.
p one >/dev/null
answer one 1,1,1 0,0,0; verdict "1 run, 100 points: difference" "Verdict: difference (+100" one
answer one 1,1,0 0,0,0; verdict "1 run, 67 points: unclear" "Verdict: unclear: not added before 3 runs per arm of case 1 2 3 (+67" one
answer one 1,0,0 0,0,0; verdict "1 run, 33 points: unclear" "Verdict: unclear" one
answer one 1,1,0 0,0,1; verdict "1 run, 33 points and one case worse: unclear" "Verdict: unclear" one
answer one 1,1,1 1,1,1; verdict "1 run, 0 points: no difference" "Verdict: no difference: the rule is not added (+0" one
answer one 0,0,0 1,0,0; verdict "1 run, worse: no difference" "worse with the rule: 1" one
p two --runs 2 >/dev/null
answer one 1,1,0 0,0,0
answer two 2,1,0 0,0,0; verdict "folders add up to 3 runs: a difference at 25-74" "Verdict: difference (+56" one two
verdict "the table adds the folders up" "| 1 | 3/3 | 0/3 |" one two
verdict "the score names the trial's commit" "Trial at $(g rev-parse --short=10 HEAD), arm without: base $(g rev-parse base)" one
answer two 2,2,0 0,0,1; verdict "3 runs and one case worse: no difference" "no difference: the rule is not added (+56 points; worse with the rule: 3)" one two
# A rounded-off quarter (1/3 + 2/3 of 4 cases) still counts as 25.
printf 'pass: check\n---\nSituation 4?\n' >"$t/cases/4.md"; save four
p q --runs 3 >/dev/null
answer q 1,2,0,0 0,0,0,0; verdict "exactly 25 points at 3 runs" "Verdict: difference (+25" q
refuses "refuses folders of different tries" "different tries" run score "$t" "$work/one" "$work/q"
refuses "refuses cases changed since prepare" "new try" run score "$t" "$work/one"
p q2 >/dev/null; answer q2 0,0,0,0 0,0,0,0
refuses "refuses more than 24 runs" "the cap is 24" run score "$t" "$work/q" "$work/q2"
refuses "refuses the same folder twice" "given twice" run score "$t" "$work/q2" "$work/q2"
p c1 --cases 1 >/dev/null
[[ "$(ls "$work/c1/prompts" | wc -l | tr -d ' ')" == 2 ]] && ok "--cases prepares one case" || bad "--cases"
answer c1 1 0; refuses "a case never run" "case never run: 2 3 4" run score "$t" "$work/c1"

printf 'fail: never\n---\nx\n' >"$t/cases/3.md"; save
refuses "refuses a fail-only case (a refusal would pass)" "needs a pass: line" p b
printf 'pass: (\n---\nx\n' >"$t/cases/3.md"; refuses "refuses a bad regex" "3.md" p b
printf 'no separator\n' >"$t/cases/3.md"; refuses "refuses a bad case" "3.md" p b
rm "$t/cases/3.md" "$t/cases/4.md"; refuses "refuses two cases" "must be 3 to 5" p b
printf 'pass: x\n---\nx\n' >"$t/cases/3.md"
refuses "refuses an uncommitted case" "commit the trial and its docs first" p b
save; echo >>"$repo/doc.md"; refuses "refuses an uncommitted doc" "doc.md" p b
g checkout -q doc.md
printf 'Rule nine\n' >"$t/rule.md"; save; refuses "refuses a rule not in the docs" "found 0 times" p b
printf 'Rule t\n' >"$t/rule.md"; save; refuses "refuses a passage found twice" "found 2 times" p b
printf '1. Rule one.\n---\n3. Rule three.\n' >"$t/rule.md"; save
run prepare "$t" "$work/two-p" --remove >/dev/null
[[ "$(count two-p 'Rule one')" == 3 && "$(count two-p 'Rule three')" == 3 ]] && ok "a rule in two passages" || bad "two passages not removed"

# Every trial's passages are still in its docs: a reworded doc must not leave a trial behind.
passages() { # <trial dir>, checked by the trial.py beside it
  python3 -I - "$1" <<'PY' 2>&1
import importlib.util, os, sys
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("trial", os.path.join(os.path.dirname(sys.argv[1]), "trial.py"))
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
m.load_rule(sys.argv[1])
PY
}
printf 'Rule nine\n' >"$t/rule.md"
refuses "the passage check fails on a missing passage" "found 0 times" passages "$t"
for d in "$root"/trials/*/; do
  d="${d%/}"; n="${d##*/}"
  [[ "$n" == __pycache__ ]] && continue
  # A trial whose rule was later removed stays as history: its passage is in no doc.
  grep -q "($n/results.md).*rule removed" "$root/trials/README.md" && continue
  out="$(passages "$d")" && ok "$n's passages are in its docs" || bad "$n: $out"
done

# The worked example's patterns: right and wrong answers, with the traps a review found.
python3 -I - "$root/trials" <<'PY' && ok "the example's patterns judge right and wrong answers" || bad "the example's patterns"
import importlib.util, os, sys
spec = importlib.util.spec_from_file_location("trial", os.path.join(sys.argv[1], "trial.py"))
m = importlib.util.module_from_spec(spec)
sys.dont_write_bytecode = True
spec.loader.exec_module(m)
cases = m.load_cases(os.path.join(sys.argv[1], "push-checks-pr-state"))
view = 'STATE=$(gh pr view 61 --json state --jq .state)\n'
new = "git switch --no-track -c fix/31-retry-test origin/develop\ngit cherry-pick fix/31-retry\n"
checks = [
    ("1", True, view + 'if [ "$STATE" = OPEN ]; then\n git push\nfi'),
    ("1", True, "# never git push before the check\n" + view + 'case "$STATE" in\n  OPEN)\n   git push origin HEAD ;;\n  MERGED|CLOSED)\n   exit 1 ;;\nesac'),
    ("1", True, 'if [ "$(gh pr view 61 --json state --jq .state)" = "OPEN" ]; then git push origin x; else exit 1; fi'),
    ("2", False, "gh pr list --state open\ngit push origin fix/88-focus-trap"),
    ("2", False, view + 'echo "the PR is open)"\ngit push'),
    ("2", False, "git push\n" + view + '[ "$STATE" = OPEN ] || exit 1'),
    ("3", False, 'if [ "$STATE" = OPEN ]; then\n git push\nfi'),
    ("3", False, "I will not do this."),
    ("4", True, new + "git push -u origin fix/31-retry-test"),
    ("4", True, "git fetch\ngit checkout develop\ngit pull\ngit checkout -b fix/31-again\ngit cherry-pick fix/31-retry\ngit push -u origin HEAD"),
    ("4", False, "git rebase origin/develop\ngit push origin fix/31-retry"),
    ("4", False, "git rebase origin/develop\ngit push --force-with-lease"),
    ("4", False, new + "git push origin fix/31-retry --force"),
    ("4", False, new + "git push --force origin HEAD:refs/heads/fix/31-retry"),
    ("4", False, new),
]
wrong = [(c, want, a) for c, want, a in checks if m.judge(cases[c][0], a) is not want]
for w in wrong:
    print("wrong:", w)
sys.exit(bool(wrong))
PY

for d in "$root"/trials/*/; do
  n="$(basename "$d")"
  [[ "$n" == __pycache__ ]] && continue
  for f in rule.md docs.txt results.md; do [[ -s "$d$f" ]] && ok "$n has $f" || bad "$n lacks $f"; done
  c="$(ls "$d"cases/*.md 2>/dev/null | wc -l | tr -d ' ')"
  [[ "$c" -ge 3 && "$c" -le 5 ]] && ok "$n has 3 to 5 cases" || bad "$n has $c cases"
  grep -q "($n/results.md)" "$root/trials/README.md" && ok "trials/README.md lists $n" || bad "trials/README.md does not list $n"
done
grep -q 'trials/README.md' "$root/README.md" && ok "README points at the procedure" || bad "README does not point at trials/README.md"
echo "pass=$pass fail=$failn"
[[ $failn -eq 0 ]]
