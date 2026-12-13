#!/usr/bin/env bash
# agent-context.sh (#197, spec #196 invariants 3, 5, 6) against fake agent transcripts in an
# opted-in repo: silent outside an agent session (plain repo, no brief line, coordinator), the
# brief's own figures, owner turns only, soft once, midpoint once (a jump gives only it), hard
# every owner turn, reset after a drop below soft, fail-open (no python3, no transcript),
# Antigravity payloads and ag-chain.sh, and the wiring. Temporary COORDINATOR_HOME.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
plugin="$root/plugins/coordinator"; hooks="$plugin/hooks"
w="$root/tests/.work/agent-context"; rm -rf "${w:?}"; mkdir -p "$w/config/projects/p" "$w/ledger" "$w/unit" "$w/plain"
export COORDINATOR_HOME="$w/home" CLAUDE_CONFIG_DIR="$w/config" ANTIGRAVITY_BRAIN_DIR="$w/brain"
unset SOFT_AT HARD_AT ROTATE_AT CONTEXT_WINDOW COORDINATOR_AGENT_CONTEXT
touch "$w/ledger/COORDINATION.md"
U="$(cd "$w/unit" && pwd -P)"; PL="$(cd "$w/plain" && pwd -P)"
for r in "$U" "$PL"; do git -C "$r" init -q -b main; git -C "$r" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init; done
git -C "$U" config coordinator.reportTo "Coordinator: Demo"
git -C "$U" checkout -q -b agent/7

pass=0; failn=0
ok()  { pass=$((pass+1)); echo "PASS $1"; }
bad() { failn=$((failn+1)); printf 'FAIL %s\n%s\n' "$1" "${2:-}"; }
has() { [[ "$3" == *"$2"* ]] && ok "$1" || bad "$1 (want: $2)" "$3"; }
none() { [[ -z "$2" ]] && ok "$1" || bad "$1 (want no output)" "$2"; }
lacks() { [[ "$3" != *"$2"* ]] && ok "$1" || bad "$1 (must not say: $2)" "$3"; }

BRIEF='You are **Agent: demo** in project Demo.\n\nYour coordinator is the session **Coordinator: Demo**.\n\n12. Context. Past 250k (soft) the owner decides ... Past 400k (hard): stop.'
# transcript <sid> <tokens> [brief text]: the brief as the first user message, then one assistant
# turn of that context size. Rewriting it with fewer tokens is a compaction.
transcript() {
  local sid="$1" n="$2" brief="${3-$BRIEF}"
  {
    [[ -n "$brief" ]] && printf '{"type":"user","uuid":"u1","origin":{"kind":"human"},"message":{"role":"user","content":"%s"}}\n' "$brief"
    printf '{"type":"user","uuid":"u2","message":{"role":"user","content":"go on"}}\n'
    printf '{"type":"assistant","message":{"usage":{"input_tokens":10,"cache_read_input_tokens":%d,"cache_creation_input_tokens":0}}}\n' $((n - 10))
  } >"$w/config/projects/p/$sid.jsonl"
}
tp() { printf '%s' "$w/config/projects/p/$1.jsonl"; }
prompt() { # sid [prompt text] [cwd]
  printf '{"session_id":"%s","transcript_path":"%s","cwd":"%s","hook_event_name":"UserPromptSubmit","prompt":"%s"}' \
    "$1" "$(tp "$1")" "${3:-$U}" "${2:-status?}" | bash "$hooks/agent-context.sh"; }

echo "--- not an agent session: silent"
transcript a-plain 320000
none "plain repo (no coordinator.reportTo): silent at 320k" "$(prompt a-plain status? "$PL")"
transcript a-nobrief 460000 ""
none "opted-in repo without the brief line: silent at 460k" "$(prompt a-nobrief)"
transcript a-tool 460000 ""
printf '{"type":"user","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"x","content":"Your coordinator is the session **Coordinator: Demo**."}]}}\n' >>"$(tp a-tool)"
none "brief line only in a tool result: silent" "$(prompt a-tool)"
transcript a-other 460000 'Your coordinator is the session **Coordinator: Other**.'
none "brief of another coordinator: silent" "$(prompt a-other)"
transcript c-coord 460000
bash "$plugin/scripts/register.sh" c-coord "$w/ledger" >/dev/null
none "registered coordinator: silent" "$(prompt c-coord)"
transcript a-sent 320000 ""
mkdir -p "$COORDINATOR_HOME/state/a-sent"; echo "2026-01-01T00:00:00Z ready - abc1234" >"$COORDINATOR_HOME/state/a-sent/reports"
has  "a sent report marks an agent: soft line" 'Agent at 320k / soft 250k, hard 400k' "$(prompt a-sent)"
transcript a-off 460000
none "COORDINATOR_AGENT_CONTEXT=off: silent" "$(export COORDINATOR_AGENT_CONTEXT=off; prompt a-off)"

for x in a-plain a-nobrief a-tool a-other c-coord; do
  [[ ! -e "$COORDINATOR_HOME/state/$x/agent-context" ]] && ok "$x: no agent-context state" || bad "$x: state written"
done
[[ ! -e "$COORDINATOR_HOME/state/a-nobrief" ]] && ok "not an agent: no state folder created" || bad "not an agent: state folder created"

echo "--- below soft, soft once, midpoint once, hard every owner turn"
transcript a1 249999
none "249999: silent" "$(prompt a1)"
transcript a1 260000
out="$(prompt a1)"
has  "soft: one line with the figures" 'Agent at 260k / soft 250k, hard 400k: past soft the owner decides.' "$out"
has  "soft: asks go on here, or rotate" 'ask: go on here, or rotate' "$out"
has  "soft: each call re-reads" 'each further call re-reads your whole context' "$out"
has  "soft: no answer keeps the default" 'no answer: finish the current issue, take no new one' "$out"
has  "soft: UserPromptSubmit additionalContext" '"hookEventName":"UserPromptSubmit","additionalContext"' "$out"
lacks "soft: never blocks" '"decision"' "$out"
none "soft: second owner turn silent" "$(prompt a1)"
transcript a1 300000
none "still before the midpoint (325k): silent" "$(prompt a1)"
transcript a1 330000
out="$(prompt a1)"
has  "midpoint: one line" 'Agent at 330k, past the midpoint 325k of soft 250k, hard 400k: ask the owner again' "$out"
lacks "midpoint: not the soft line" 'past soft the owner decides' "$out"
none "midpoint: next owner turn silent" "$(prompt a1)"
transcript a1 400000
out="$(prompt a1)"
has  "hard (400k): the hard line" 'Agent at 400k / hard 400k: stop at the next safe point (commit, push), write the handover' "$out"
has  "hard: blocked: rotate" 'report \"blocked: rotate\"' "$out"
lacks "hard: never blocks" '"decision"' "$out"
has  "hard: again on the next owner turn" 'Agent at 400k / hard 400k' "$(prompt a1)"
has  "hard: and the one after" 'Agent at 400k / hard 400k' "$(prompt a1)"

echo "--- a jump past the midpoint gives only the midpoint line"
transcript a2 360000
out="$(prompt a2)"
has  "jump: the midpoint line" 'past the midpoint 325k' "$out"
lacks "jump: no soft line" 'past soft the owner decides' "$out"
[[ "$(grep -c 'Agent at' <<<"$out")" == 1 ]] && ok "jump: exactly one line" || bad "jump: more than one line" "$out"
none "jump: next owner turn silent" "$(prompt a2)"

echo "--- owner turns only: a coordinator message past soft is silent, the owner's next prompt is warned"
transcript a3 270000
none "cross-session message: silent" "$(prompt a3 '<cross-session-message from=\"Coordinator: Demo\">PR #3 merged. Next: #4</cross-session-message>')"
none "task notification: silent" "$(prompt a3 '<task-notification><task-id>x</task-id></task-notification>')"
has  "owner's next prompt: the soft line (not given before)" 'Agent at 270k / soft 250k' "$(prompt a3)"
transcript a3 410000
none "hard, coordinator message: silent" "$(prompt a3 '<cross-session-message>Next: stand by</cross-session-message>')"
has  "hard, owner turn: the hard line" 'Agent at 410k / hard 400k' "$(prompt a3)"

echo "--- reset after a drop below soft (compaction)"
transcript a4 340000
has  "before compaction: midpoint line" 'past the midpoint' "$(prompt a4)"
transcript a4 90000
none "after compaction (90k): silent" "$(prompt a4)"
[[ "$(cat "$COORDINATOR_HOME/state/a4/agent-context")" == "250000 400000" ]] && ok "reset: stage cleared, figures kept" \
  || bad "reset: stage kept" "$(cat "$COORDINATOR_HOME/state/a4/agent-context")"
transcript a4 255000
has  "past soft again: the soft line again" 'Agent at 255k / soft 250k' "$(prompt a4)"

echo "--- the brief's own figures"
B5='Your coordinator is the session **Coordinator: Demo**.\n\n12. Context. Past <180k> (soft) the owner decides ... Past <300k> (hard): stop.'
transcript a5 190000 "$B5"
has  "brief 180k / 300k: soft line with those figures" 'Agent at 190k / soft 180k, hard 300k' "$(prompt a5)"
transcript a5 245000 "$B5"
has  "brief: midpoint 240k" 'past the midpoint 240k of soft 180k, hard 300k' "$(prompt a5)"
transcript a5 300000 "$B5"
has  "brief: hard at 300k" 'Agent at 300k / hard 300k' "$(prompt a5)"
transcript a6 270000 'Your coordinator is the session **Coordinator: Demo**.\n\nPast 400k (soft), 300k (hard).'
has  "brief figures soft >= hard: kit defaults" 'Agent at 270k / soft 250k, hard 400k' "$(prompt a6)"
transcript a-part 190000 'Your coordinator is the session **Coordinator: Demo**.\n\nPast 180k (soft) the owner decides.'
has  "only the soft figure in the brief: it stays, hard defaults" 'Agent at 190k / soft 180k, hard 400k' "$(prompt a-part)"
transcript a-hpart 260000 'Your coordinator is the session **Coordinator: Demo**.\n\nPast 300k (hard): stop.'
has  "only the hard figure in the brief: it stays, soft defaults" 'Agent at 260k / soft 250k, hard 300k' "$(prompt a-hpart)"
B80='Your coordinator is the session **Coordinator: Demo**.\n\nPast 80k (soft) ... Past 200k (hard).'
transcript a-low 90000 "$B80"
none "brief soft 80k, context 90k: under 100k nothing is read" "$(prompt a-low)"
[[ ! -e "$COORDINATOR_HOME/state/a-low" ]] && ok "under 100k: no state folder" || bad "under 100k: state folder created"
transcript a-low 100000 "$B80"
has  "brief soft 80k: warned from 100k" 'Agent at 100k / soft 80k, hard 200k' "$(prompt a-low)"
transcript a-low 90000 "$B80"
none "brief soft 80k, back to 90k: past soft, already warned" "$(prompt a-low)"
transcript a-low 70000 "$B80"
none "brief soft 80k, 70k: below the kept soft" "$(prompt a-low)"
[[ "$(cat "$COORDINATOR_HOME/state/a-low/agent-context")" == "80000 200000" ]] && ok "kept figures reset the stage below their soft" || bad "kept figures" "$(cat "$COORDINATOR_HOME/state/a-low/agent-context")"
transcript a7 270000 'Your coordinator is the session **Coordinator: Demo**.'
has  "no figures in the brief: kit defaults" 'Agent at 270k / soft 250k, hard 400k' "$(prompt a7)"
transcript a8 270000
has "SOFT_AT / HARD_AT do not change the brief's figures" 'soft 250k, hard 400k' "$(SOFT_AT=100k HARD_AT=900k prompt a8)"

echo "--- fail-open"
nopy="$w/nopy"; mkdir -p "$nopy"
for c in bash cat sed head awk git grep mkdir rm env tr paste dirname date jq; do
  p="$(command -v "$c" 2>/dev/null)" && ln -sf "$p" "$nopy/$c"
done
transcript a9 460000
none "no python3: silent" "$(printf '{"session_id":"a9","transcript_path":"%s","cwd":"%s","prompt":"hi"}' "$(tp a9)" "$U" | PATH="$nopy" bash "$hooks/agent-context.sh")"
none "no transcript: silent" "$(printf '{"session_id":"a-none","cwd":"%s","prompt":"hi"}' "$U" | bash "$hooks/agent-context.sh")"
printf 'not json\n' >"$w/config/projects/p/a-junk.jsonl"
none "unreadable transcript: silent" "$(prompt a-junk)"
transcript a-nousage 0; sed -i.bak '$d' "$(tp a-nousage)"
none "no usage yet: silent" "$(prompt a-nousage)"
none "bad session id: silent" "$(printf '{"session_id":"../x","cwd":"%s","prompt":"hi"}' "$U" | bash "$hooks/agent-context.sh")"
none "empty input: silent" "$(printf '' | bash "$hooks/agent-context.sh")"

echo "--- Antigravity"
agt() { # cid tokens
  mkdir -p "$w/brain/$1/.system_generated/logs"
  { printf '{"step_index":0,"source":"USER_EXPLICIT","type":"USER_INPUT","content":"Your coordinator is the session **Coordinator: Demo**. Past 250k (soft), 400k (hard)."}\n'
    printf '{"step_index":1,"source":"MODEL","type":"PLANNER_RESPONSE","input_tokens":10,"cache_read_tokens":%d}\n' $(($2 - 10)); } \
    >"$w/brain/$1/.system_generated/logs/transcript.jsonl"
}
agp() { printf '{"conversationId":"%s","hookEventName":"PreInvocation","workspacePaths":["%s"],"lastUserInput":"%s"}' "$1" "${3:-$U}" "${2:-status?}" | bash "$hooks/agent-context.sh"; }
agt g-ok 100000; agt g-soft 280000
[[ "$(agp g-ok)" == '{}' ]] && ok "AG below soft: {}" || bad "AG below soft" "$(agp g-ok)"
[[ "$(agp g-soft status? "$PL")" == '{}' ]] && ok "AG plain repo: {}" || bad "AG plain repo" "$(agp g-soft status? "$PL")"
[[ "$(agp g-soft '<cross-session-message>x</cross-session-message>')" == '{}' ]] && ok "AG notice turn: {}" || bad "AG notice turn"
out="$(agp g-soft)"
has  "AG soft: injectSteps" '{"injectSteps":[{"systemMessage":{"systemMessage":"Agent at 280k / soft 250k, hard 400k' "$out"
[[ "$(agp g-soft)" == '{}' ]] && ok "AG soft once: {}" || bad "AG soft twice"
chain_cmd() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1]))["coordinator-hooks"]["PreInvocation"]; print(d[0]["command"].split("ag-chain.sh ",1)[1])' "$plugin/hooks.json"; }
agt g-hard 450000
# shellcheck disable=SC2046
out="$(printf '{"conversationId":"g-hard","hookEventName":"PreInvocation","workspacePaths":["%s"],"lastUserInput":"status?"}' "$U" | bash "$hooks/ag-chain.sh" $(chain_cmd))"
has  "AG chain: the hard line in one injectSteps" 'Agent at 450k / hard 400k' "$out"
python3 -I -c 'import json,sys; json.loads(sys.argv[1])' "$out" && ok "AG chain: valid JSON" || bad "AG chain JSON" "$out"

echo "--- drift: detection as report-guard.sh"
pyblock() { # the coordinator-line pattern and text_of() of a hook's transcript scan
  awk '/^pat = re.compile\(r"Your coordinator is the session/ { print } /^def text_of/ { f = 1 } f { print } f && /^    return None$/ { f = 0 }' "$1"
}
a="$(pyblock "$hooks/agent-context.sh")"; b="$(pyblock "$hooks/report-guard.sh")"
[[ -n "$a" && "$a" == "$b" ]] && ok "the detection regex and text_of() are identical to report-guard.sh" \
  || bad "agent detection drifted from report-guard.sh" "$(diff <(printf '%s\n' "$a") <(printf '%s\n' "$b"))"
notice() { grep -o 'task-notification|cross-session-message|side-sessions-event|ci-monitor-event) *\]\]' "$1" | head -n 1; }
[[ -n "$(notice "$hooks/agent-context.sh")" && "$(notice "$hooks/agent-context.sh" | tr -d ' ')" == "$(notice "$hooks/rotation-guard.sh" | tr -d ' ')" ]] \
  && ok "the owner-turn filter is the one of rotation-guard.sh" || bad "owner-turn filter drifted from rotation-guard.sh"

echo "--- wiring"
python3 -I - "$plugin" <<'PY' && ok "wired: Claude UserPromptSubmit, Antigravity PreInvocation chain" || bad "agent-context wiring"
import json, sys
p = sys.argv[1]
cc = json.load(open(p + "/hooks/hooks.json"))["hooks"]["UserPromptSubmit"]
assert any("hooks/agent-context.sh" in h["command"] for e in cc for h in e["hooks"])
ag = json.load(open(p + "/hooks.json"))["coordinator-hooks"]["PreInvocation"]
assert any("ag-chain.sh prompt" in e["command"] and " agent-context.sh" in e["command"] for e in ag)
PY

rm -rf "${w:?}"
echo "passed $pass, failed $failn"
[[ $failn -eq 0 ]]
