#!/usr/bin/env bash
# hooks/reviewer-verdict.sh (#149): a SubagentStop payload from coordinator:reviewer whose output
# starts "Verdict: APPROVE" with one "PR:" and one full "Head:" line writes the record merge-pr.sh
# reads; nothing else writes one (another agent printing the same text, a spec verdict, CHANGES
# REQUIRED, a short or second head, Antigravity). Both jq and the python3 fallback.
set -uo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
hook="$root/plugins/coordinator/hooks/reviewer-verdict.sh"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
export COORDINATOR_HOME="$tmp/home"
V="$COORDINATOR_HOME/verdicts"
pass=0; failn=0
ok() { pass=$((pass+1)); echo "PASS $1"; }
bad() { failn=$((failn+1)); echo "FAIL $1"; [[ -n "${2:-}" ]] && printf '%s\n' "$2"; return 0; }
SHA=ABCDEF1234567890abcdef1234567890abcdef12
LOW=abcdef1234567890abcdef1234567890abcdef12
APPROVE="Verdict: APPROVE
PR: Own-er/Re.po#7
Head: $SHA
1. [low] a.sh:3 - nit - none
Tests missing: none"

# fire <agent type> <message> [extra json]: runs the hook, sets out
fire() {
  local p x="${3:-}"; [[ -n "$x" ]] || x='{}'
  p="$(python3 -I -c 'import json,sys; d={"session_id":"s1","hook_event_name":"SubagentStop","agent_id":"a1","agent_type":sys.argv[1],"last_assistant_message":sys.argv[2],"stop_hook_active":False}; d.update(json.loads(sys.argv[3])); print(json.dumps(d))' "$1" "$2" "$x")"
  out="$(printf '%s' "$p" | bash "$hook" 2>&1)"
}
none() { # name: no record written, no output
  if [[ -z "$(ls -A "$V" 2>/dev/null)" && -z "$out" ]]; then ok "$1: no record"; else bad "$1: wrote a record or printed" "$(ls -A "$V" 2>/dev/null; echo "$out")"; fi
  rm -rf "$V"
}

for mode in jq python3; do
  if [[ $mode == python3 ]]; then export COORDINATOR_NO_JQ=1; elif ! command -v jq >/dev/null 2>&1; then continue; fi
  rm -rf "$V"
  fire coordinator:reviewer "$APPROVE"
  f="$V/own-er__re.po__7__$LOW"
  [[ -f "$f" && -z "$out" ]] && ok "$mode: Reviewer APPROVE writes $(basename "$f"), silently" || bad "$mode: no record" "$(ls -A "$V" 2>/dev/null; echo "$out")"
  [[ "$(head -n 1 "$f" 2>/dev/null)" == "Verdict: APPROVE" ]] && grep -q "^Head: $SHA$" "$f" 2>/dev/null \
    && ok "$mode: the record holds the Reviewer's output" || bad "$mode: record content" "$(cat "$f" 2>/dev/null)"
  [[ -z "$(find "$V" -name '.tmp.*' 2>/dev/null)" ]] && ok "$mode: no temp file left" || bad "$mode: temp file left"
  rm -rf "$V"
  fire general-purpose "$APPROVE"; none "$mode: a general-purpose agent printing Verdict: APPROVE"
  fire coordinator:oneoff-builder "$APPROVE"; none "$mode: a builder printing Verdict: APPROVE"
  fire "" "$APPROVE"; none "$mode: no agent type"
  fire coordinator:reviewer "Verdict (spec #7): APPROVE
PR: o/r#7
Head: $SHA"; none "$mode: a spec verdict"
  fire coordinator:reviewer "${APPROVE/APPROVE/CHANGES REQUIRED}"; none "$mode: CHANGES REQUIRED"
  fire coordinator:reviewer "Verdict: APPROVE | CHANGES REQUIRED | BLOCK
PR: o/r#7
Head: $SHA"; none "$mode: the template line"
  fire coordinator:reviewer "Summary first
$APPROVE"; none "$mode: verdict not on the first line"
  fire coordinator:reviewer "${APPROVE/Head: $SHA/Head: abcdef1}"; none "$mode: a short head"
  fire coordinator:reviewer "$APPROVE
Head: 1111111111111111111111111111111111111111"; none "$mode: two Head lines"
  fire coordinator:reviewer "Verdict: APPROVE
PR: #7
Head: $SHA"; none "$mode: no repo in the PR line"
  fire coordinator:reviewer ""; none "$mode: empty output"
  fire coordinator:reviewer "$APPROVE" '{"conversationId":"ag-1"}'
  [[ "$out" == "{}" && -z "$(ls -A "$V" 2>/dev/null)" ]] && ok "$mode: Antigravity payload -> {} and no record" || bad "$mode: Antigravity" "$out"
  rm -rf "$V"
done
unset COORDINATOR_NO_JQ

# A Reviewer run twice on the same head: the later output replaces the record atomically
fire coordinator:reviewer "$APPROVE"
fire coordinator:reviewer "${APPROVE/nit/second run}"
grep -q 'second run' "$V/own-er__re.po__7__$LOW" && ok "a second pass replaces the record" || bad "second pass"
# An unwritable verdicts dir: nothing written, the hook still exits 0 and prints nothing
rm -rf "$V"; mkdir -p "$COORDINATOR_HOME"; : >"$V"
fire coordinator:reviewer "$APPROVE"; rc=$?
[[ $rc -eq 0 && -z "$out" && -f "$V" ]] && ok "unwritable verdicts dir: silent, no record" || bad "unwritable dir" "$out"

echo "passed $pass, failed $failn"
[[ $failn -eq 0 ]]
