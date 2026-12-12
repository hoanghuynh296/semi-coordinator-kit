#!/usr/bin/env bash
# hooks/reviewer-verdict.sh (#149). The captured SubagentStop shape (fixtures/reviewer-verdict:
# no last_assistant_message, the text in the last SubagentHandback call of agent_transcript_path)
# in a registered coordinator session writes the record merge-pr.sh reads. Nothing else writes
# one: an unregistered session, another agent printing the same text, verdict text in a tool
# result, a spec verdict, CHANGES REQUIRED, a short or second head, Antigravity. A skipped
# Reviewer output leaves one reason line naming PR and head. Both jq and the python3 fallback.
set -uo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
hook="$root/plugins/coordinator/hooks/reviewer-verdict.sh"
fx="$root/tests/fixtures/reviewer-verdict"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
export COORDINATOR_HOME="$tmp/home"
V="$COORDINATOR_HOME/verdicts"
SID=coord-sess-1
mkdir -p "$COORDINATOR_HOME/sessions"; printf 'ledger=%s\nproject=%s\n' "$tmp" "$tmp" >"$COORDINATOR_HOME/sessions/$SID"
pass=0; failn=0
ok() { pass=$((pass+1)); echo "PASS $1"; }
bad() { failn=$((failn+1)); echo "FAIL $1"; [[ -n "${2:-}" ]] && printf '%s\n' "$2"; return 0; }
H=abcdef1234567890abcdef1234567890abcdef12
REC="$V/o__r__7__$H"

# payload <transcript> [json overrides]: the captured payload with this session and transcript
payload() {
  local x="${2:-}"; [[ -n "$x" ]] || x='{}'
  python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); d.update(session_id=sys.argv[2], agent_transcript_path=sys.argv[3]); d.update(json.loads(sys.argv[4])); print(json.dumps(d))' \
    "$fx/payload.json" "$SID" "$1" "$x"
}
# entry <role> <kind> <text>: one transcript line (assistant handback or text, user tool result)
entry() {
  python3 -I -c '
import json, sys
role, kind, t = sys.argv[1:4]
c = {"handback": {"type": "tool_use", "id": "h", "name": "SubagentHandback", "input": {"message": t}},
     "text": {"type": "text", "text": t},
     "result": {"type": "tool_result", "tool_use_id": "x", "content": t}}[kind]
print(json.dumps({"type": role, "message": {"role": role, "content": [c]}}))' "$@"
}
say() { entry assistant handback "$1" >"$tmp/t.jsonl"; }
fire() { out="$(printf '%s' "$1" | bash "$hook" 2>&1)"; }
none() { # name: no record written, no output
  if [[ -z "$(ls "$V" 2>/dev/null)" && -z "$out" ]]; then ok "$1: no record"; else bad "$1: wrote a record or printed" "$(ls "$V" 2>/dev/null; echo "$out")"; fi
}
skipped() { # name needle: no record, .last-skip holds the needle
  none "$1"; grep -qF -- "$2" "$V/.last-skip" 2>/dev/null && ok "$1: skip line" || bad "$1: skip line lacks '$2'" "$(cat "$V/.last-skip" 2>/dev/null)"
  rm -rf "$V"
}
APPROVE="Verdict: APPROVE
PR: o/r#7
Head: $H
Tests missing: none"

# No line cap (#190): every finding with its severity and confidence stays in an APPROVE record.
LONG="Verdict: APPROVE
PR: o/r#7
Head: $H
$(for i in $(seq 1 20); do echo "$i. [low, unsure] a.py:$i - problem - fix"; done)
Tests missing: none
Unverified: none
Scope: ok"

for mode in jq python3; do
  if [[ $mode == python3 ]]; then export COORDINATOR_NO_JQ=1; elif ! command -v jq >/dev/null 2>&1; then continue; fi
  rm -rf "$V"
  say "$LONG"; fire "$(payload "$tmp/t.jsonl")"
  [[ "$(grep -c '^[0-9]*\. \[low, unsure\]' "$REC" 2>/dev/null)" == 20 ]] && grep -q '^Scope: ok$' "$REC" \
    && ok "$mode: a long APPROVE with [severity, confidence] findings is recorded whole" || bad "$mode: long APPROVE" "$(cat "$REC" 2>/dev/null)"
  rm -rf "$V"
  fire "$(payload "$fx/agent.jsonl")"
  [[ -f "$REC" && -z "$out" ]] && ok "$mode: captured shape writes the record from SubagentHandback, silently" || bad "$mode: captured shape" "$(ls -A "$V" 2>/dev/null; echo "$out")"
  [[ "$(head -n 1 "$REC" 2>/dev/null)" == "Verdict: APPROVE" ]] && grep -q "^Head: $H$" "$REC" 2>/dev/null && ! grep -q "o/r#9" "$REC" 2>/dev/null \
    && ok "$mode: the record holds the Reviewer's handback, not the tool result" || bad "$mode: record content" "$(cat "$REC" 2>/dev/null)"
  [[ -z "$(find "$V" -name '.tmp.*' 2>/dev/null)" ]] && ok "$mode: no temp file left" || bad "$mode: temp file left"
  rm -rf "$V"
  fire "$(payload "$fx/agent.jsonl" '{"session_id":"other-sess"}')"; none "$mode: an unregistered session"
  fire "$(payload "$fx/agent.jsonl" '{"agent_type":"general-purpose"}')"; none "$mode: a general-purpose agent printing Verdict: APPROVE"
  fire "$(payload "$fx/agent.jsonl" '{"agent_type":"coordinator:oneoff-builder"}')"; none "$mode: a builder printing Verdict: APPROVE"
  fire "$(payload "$fx/agent.jsonl" '{"conversationId":"ag-1"}')"
  [[ "$out" == "{}" && -z "$(ls "$V" 2>/dev/null)" ]] && ok "$mode: Antigravity payload -> {} and no record" || bad "$mode: Antigravity" "$out"
  # last_assistant_message, when a runtime sends it, wins
  fire "$(payload "$tmp/none.jsonl" "$(python3 -I -c 'import json,sys; print(json.dumps({"last_assistant_message": sys.argv[1]}))' "$APPROVE")")"
  [[ -f "$REC" ]] && ok "$mode: last_assistant_message is read when present" || bad "$mode: last_assistant_message"
  rm -rf "$V"
  entry user result "$APPROVE" >"$tmp/t.jsonl"
  fire "$(payload "$tmp/t.jsonl")"; skipped "$mode: verdict text in a tool result" "? ? no Reviewer output"
  say "\`\`\`
**Verdict: APPROVE**
**PR:** \`o/r#7\`
Head: \`$H\`
\`\`\`"; fire "$(payload "$tmp/t.jsonl")"
  [[ -f "$REC" ]] && ok "$mode: a code fence and bold are tolerated" || bad "$mode: fence and bold" "$(cat "$V/.last-skip" 2>/dev/null)"
  rm -rf "$V"
  entry assistant text "$APPROVE" >"$tmp/t.jsonl"
  fire "$(payload "$tmp/t.jsonl")"; [[ -f "$REC" ]] && ok "$mode: the last assistant text without a handback" || bad "$mode: last assistant text"
  rm -rf "$V"
  say "Verdict (spec #7): APPROVE
PR: o/r#7
Head: $H"; fire "$(payload "$tmp/t.jsonl")"; skipped "$mode: a spec verdict" "o/r#7 $H first line"
  say "${APPROVE/APPROVE/CHANGES REQUIRED}"; fire "$(payload "$tmp/t.jsonl")"; skipped "$mode: CHANGES REQUIRED" "o/r#7 $H first line is 'Verdict: CHANGES REQUIRED'"
  say "Verdict: APPROVE | CHANGES REQUIRED | BLOCK
PR: o/r#7
Head: $H"; fire "$(payload "$tmp/t.jsonl")"; skipped "$mode: the template line" "not Verdict: APPROVE"
  say "Summary first
$APPROVE"; fire "$(payload "$tmp/t.jsonl")"; skipped "$mode: verdict not on the first line" "first line is 'Summary first'"
  say "Verdict: APPROVE
PR: o/r#7
Head: abcdef1"; fire "$(payload "$tmp/t.jsonl")"; skipped "$mode: a short head" "o/r#7 ? APPROVE without"
  say "$APPROVE
Head: 1111111111111111111111111111111111111111"; fire "$(payload "$tmp/t.jsonl")"; skipped "$mode: two Head lines" "APPROVE without"
  say "Verdict: APPROVE
PR: #7
Head: $H"; fire "$(payload "$tmp/t.jsonl")"; skipped "$mode: no repo in the PR line" "? $H APPROVE without"
done
unset COORDINATOR_NO_JQ

# No assistant entry yet: one retry, then a skip line
: >"$tmp/late.jsonl"
( sleep 0.5; entry assistant handback "$APPROVE" >>"$tmp/late.jsonl" ) &
fire "$(payload "$tmp/late.jsonl")"; wait
[[ -f "$REC" ]] && ok "an entry written late is read on the retry" || bad "retry" "$(cat "$V/.last-skip" 2>/dev/null)"
rm -rf "$V"
fire "$(payload "$tmp/missing.jsonl")"; skipped "a missing transcript after the retry" "no Reviewer output"
# A Reviewer run twice on the same head: the later output replaces the record
say "$APPROVE"; fire "$(payload "$tmp/t.jsonl")"; say "${APPROVE/none/second run}"; fire "$(payload "$tmp/t.jsonl")"
grep -q 'second run' "$REC" 2>/dev/null && ok "a second pass replaces the record" || bad "second pass"
# An unwritable verdicts dir: nothing written, the hook still exits 0 and prints nothing
rm -rf "$V"; : >"$V"
fire "$(payload "$fx/agent.jsonl")"; rc=$?
[[ $rc -eq 0 && -z "$out" && -f "$V" ]] && ok "unwritable verdicts dir: silent, no record" || bad "unwritable dir" "$out"

echo "passed $pass, failed $failn"
[[ $failn -eq 0 ]]
