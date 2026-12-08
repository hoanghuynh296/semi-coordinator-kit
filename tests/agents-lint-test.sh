#!/usr/bin/env bash
# agents-lint.sh against small unit folders: a clean one stays quiet, each finding has a fixture.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
lint="$root/plugins/coordinator/scripts/agents-lint.sh"
w="$root/tests/.work/agents-lint"; rm -rf "${w:?}"; mkdir -p "$w"

pass=0; failn=0
ok() { pass=$((pass+1)); echo "PASS $1"; }
bad() { failn=$((failn+1)); printf 'FAIL %s\n%s\n' "$1" "$out"; }
out=""; rc=0
run() { rc=0; out="$(bash "$lint" "$@" 2>&1)" || rc=$?; }
# has <name> <text> / lacks <name> <text>: on the last run's output
has() { if [[ "$out" == *"$2"* ]]; then ok "$1"; else bad "$1 (no: $2)"; fi; }
lacks() { if [[ "$out" != *"$2"* ]]; then ok "$1"; else bad "$1 (has: $2)"; fi; }
code() { if [[ $rc -eq $2 ]]; then ok "$1"; else bad "$1 (exit $rc, want $2)"; fi; }
unit() { rm -rf "${w:?}/$1"; mkdir -p "$w/$1"; printf '# Unit\n' >"$w/$1/AGENTS.md"; printf '@AGENTS.md\n' >"$w/$1/CLAUDE.md"; }
add() { printf '%s\n' "$2" >>"$w/$1/AGENTS.md"; }

unit clean
cat >>"$w/clean/AGENTS.md" <<'EOF'
- Report "PR ready" on push with the CI state (pending or green); never wait for CI.
- Never merge your own PR. Do not push directly to main.
- The coordinator waits for CI and runs `gh pr merge`.
- Do not
  wait for checks. `gh pr merge` is blocked for agents.
- Report PR ready when the local gate is green.
EOF
run "$w/clean"
code "clean unit exits 0" 0
has "clean unit has no warning" "agents-lint: 0 warning(s)"

unit big; printf 'x%.0s' $(seq 1 12100) >>"$w/big/AGENTS.md"
run "$w/big"; code "warnings keep exit 0" 0; has "over the size budget" "budget 12000"

unit noclaude; rm "$w/noclaude/CLAUDE.md"
run "$w/noclaude"; has "CLAUDE.md missing" "CLAUDE.md: missing"
unit noimport; printf 'See `@AGENTS.md` and AGENTS.md.\n```\n@AGENTS.md\n```\n' >"$w/noimport/CLAUDE.md"
run "$w/noimport"; has "CLAUDE.md without the import (code does not count)" "CLAUDE.md: does not import AGENTS.md"
unit link; rm "$w/link/CLAUDE.md"; ln -s AGENTS.md "$w/link/CLAUDE.md"
run "$w/link"; has "a link to AGENTS.md counts" "0 warning(s)"
unit dot; rm "$w/dot/CLAUDE.md"; mkdir "$w/dot/.claude"; printf 'Rules: @../AGENTS.md\n' >"$w/dot/.claude/CLAUDE.md"
run "$w/dot"; has ".claude/CLAUDE.md with a relative import counts" "0 warning(s)"
unit hop; printf '@docs/a.md\n' >"$w/hop/CLAUDE.md"; mkdir "$w/hop/docs"; printf '@../AGENTS.md\n@a.md\n' >"$w/hop/docs/a.md"
run "$w/hop"; has "an import through another file counts" "0 warning(s)"
unit noagents; rm "$w/noagents/AGENTS.md"
run "$w/noagents"; has "AGENTS.md missing" "AGENTS.md: missing"

unit wait; add wait 'Wait for CI to be green.'
run "$w/wait"; has "wait for CI" 'AGENTS.md:2: "Wait for CI" contradicts wait-ci'
unit wrap; add wrap '- After pushing, wait
  for the checks.'
run "$w/wrap"; has "a hard-wrapped line" "AGENTS.md:2:"
unit watch; add watch '```bash
gh pr checks 5 --watch
```'
run "$w/watch"; has "a watch command in code" "contradicts wait-ci"
unit report; add report 'Report PR ready once CI is green.'
run "$w/report"; has "report after CI" "contradicts report-after-ci"
unit merge; add merge 'Merge your own PR when the review passes.'
run "$w/merge"; has "self-merge" "contradicts self-merge"
unit push; add push 'Small fixes: commit directly to main.'
run "$w/push"; has "direct push" "contradicts direct-push"
unit inclaude; printf 'Always wait for CI.\n' >>"$w/inclaude/CLAUDE.md"
run "$w/inclaude"; has "CLAUDE.md text is checked" "CLAUDE.md:2:"

unit gen; add gen '<!-- BEGIN:tool-rules -->
Wait for CI.
<!-- END:tool-rules -->
<!-- other:start -->
text
<!-- other:end -->
Merge your own PR.'
run "$w/gen"
has "generated block listed" 'info: AGENTS.md: generated block "tool-rules": '
has "second marker form listed" 'generated block "other"'
has "finding inside a block names it" 'AGENTS.md:3 [generated: tool-rules]:'
has "hand-written finding does not" 'AGENTS.md:8: "'
printf 'x%.0s' $(seq 1 12100) >>"$w/gen/AGENTS.md"
run "$w/gen"; has "size splits hand-written and generated" "(hand-written 12"

mkdir -p "$w/ledger"
printf '# project\nMAX_CHARS=20000\nDROP=self-merge\nPATTERN=no-force: force.push\n' >"$w/ledger/.agents-lint"
run --ledger "$w/ledger" "$w/big"; has "budget override" "0 warning(s)"
run --ledger "$w/ledger" "$w/merge"; has "a dropped rule" "0 warning(s)"
add merge 'Then force-push.'
run --ledger "$w/ledger" "$w/merge"; has "an added pattern" "contradicts no-force (a project pattern)"
printf 'PATTERN=x: (\nNONSENSE\n' >"$w/ledger/.agents-lint"
run --ledger "$w/ledger" "$w/clean"; code "a bad config only warns" 0; has "bad pattern named" ".agents-lint:1: bad pattern"; has "bad line named" ".agents-lint:2: not understood"

unit locked; printf 'Wait for CI.\n' >>"$w/locked/CLAUDE.md"; chmod 000 "$w/locked/AGENTS.md"
run "$w/locked" "$w/push"; code "an unreadable file keeps exit 0" 0
has "unreadable file named" "warn: AGENTS.md: unreadable"
has "the unit's other files are still checked" "CLAUDE.md:2:"
has "the next unit is still checked" "contradicts direct-push"
chmod 644 "$w/locked/AGENTS.md"; chmod 000 "$w/locked/CLAUDE.md"
run "$w/locked"; has "unreadable CLAUDE.md named" "warn: CLAUDE.md: unreadable"; lacks "and not called import-less" "does not import"
chmod 644 "$w/locked/CLAUDE.md"; chmod 000 "$w/ledger/.agents-lint"
run --ledger "$w/ledger" "$w/clean"; code "an unreadable config keeps exit 0" 0; has "unreadable config named" "warn: .agents-lint: unreadable"
chmod 644 "$w/ledger/.agents-lint"

run "$w/wait" "$w/push"; has "several units" "agents-lint: 2 warning(s)"
run "$w/nothing" "$w/wait"; code "a missing folder exits 2" 2; has "and the others are still checked" "contradicts wait-ci"
run --bogus; code "unknown option exits 2" 2
(cd "$w/clean" && bash "$lint" >/dev/null) && ok "no argument checks the current folder" || bad "no argument"

echo "agents-lint: $pass passed, $failn failed"
[[ $failn -eq 0 ]]
