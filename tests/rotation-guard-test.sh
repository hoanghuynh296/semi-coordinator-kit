#!/usr/bin/env bash
# rotation-guard.sh (#47) against fake coordinator transcripts and a local ledger repo:
# ok / soft / hard, PROFILE Budgets, owner and non-owner turns, the handover and Remote Control
# handover escape (the Remote Control owner-queue item alone does not lift it), running subagents, merges in flight, the block cap, fail-open errors,
# Antigravity payloads and ag-chain.sh. Temporary COORDINATOR_HOME; the real one is untouched.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
hooks="$root/plugins/coordinator/hooks"
w="$root/tests/.work/rotation"; rm -rf "${w:?}"; mkdir -p "$w/config/projects/p" "$w/ledger/coordination/handover"
export COORDINATOR_HOME="$w/home" CLAUDE_CONFIG_DIR="$w/config" ANTIGRAVITY_BRAIN_DIR="$w/brain"
unset SOFT_AT HARD_AT ROTATE_AT CONTEXT_WINDOW COORDINATOR_ROTATE_MAX_BLOCKS
L="$w/ledger"
git -C "$L" init -q
git -C "$L" config user.email t@t; git -C "$L" config user.name t
printf '# Ledger\n\n## Owner queue (in order)\n\n1. Approve the release.\n\n## Pending starts\n\n- none\n' >"$L/COORDINATION.md"
git -C "$L" add -A; git -C "$L" commit -qm init

pass=0; failn=0
ok()  { pass=$((pass+1)); echo "PASS $1"; }
bad() { failn=$((failn+1)); printf 'FAIL %s\n%s\n' "$1" "${2:-}"; }
has() { [[ "$3" == *"$2"* ]] && ok "$1" || bad "$1 (want: $2)" "$3"; }
none() { [[ -z "$2" ]] && ok "$1" || bad "$1 (want no output)" "$2"; }
lacks() { [[ "$3" != *"$2"* ]] && ok "$1" || bad "$1 (must not say: $2)" "$3"; }

# transcript <sid> <tokens> [start] [extra jsonl lines...]: an owner prompt, then the extra
# lines, then one assistant turn of that context size. start: the first record's timestamp.
# LAST_AT: the assistant turn's timestamp (default now); CACHE_1H: its 1-hour cache write.
transcript() {
  local sid="$1" n="$2" start="${3:-2026-01-01T00:00:00.000Z}"; shift 3 || shift $#
  local hour=""; [[ -n "${CACHE_1H:-}" ]] && hour=",\"cache_creation\":{\"ephemeral_1h_input_tokens\":$CACHE_1H}"
  {
    printf '{"type":"user","uuid":"u-owner-1","timestamp":"%s","origin":{"kind":"human"},"message":{"role":"user","content":"status?"}}\n' "$start"
    for l in "$@"; do printf '%s\n' "$l"; done
    printf '{"type":"assistant","timestamp":"%s","message":{"usage":{"input_tokens":10,"cache_read_input_tokens":%d,"cache_creation_input_tokens":0%s}}}\n' "${LAST_AT:-$(date -u +%Y-%m-%dT%H:%M:%SZ)}" $((n - 10)) "$hour"
  } >"$w/config/projects/p/$sid.jsonl"
}
reg() { bash "$root/plugins/coordinator/scripts/register.sh" "$1" "$L" >/dev/null; }
tp() { printf '%s' "$w/config/projects/p/$1.jsonl"; }
prompt() { # sid [prompt text]
  printf '{"session_id":"%s","transcript_path":"%s","hook_event_name":"UserPromptSubmit","prompt":"%s"}' "$1" "$(tp "$1")" "${2:-status?}" \
    | bash "$hooks/rotation-guard.sh" prompt; }
stop() { # sid [stop_hook_active]
  printf '{"session_id":"%s","transcript_path":"%s","hook_event_name":"Stop","stop_hook_active":%s}' "$1" "$(tp "$1")" "${2:-false}" \
    | bash "$hooks/rotation-guard.sh" stop; }

echo "--- ok, soft, hard"
reg c-ok;   transcript c-ok 120000
reg c-soft; transcript c-soft 320000
reg c-hard; transcript c-hard 460000
transcript lane-1 900000
none "ok: no prompt output"                "$(prompt c-ok)"
none "ok: no stop output"                  "$(stop c-ok)"
none "unregistered: silent at 900k"        "$(prompt lane-1)$(stop lane-1)"
out="$(prompt c-soft)"
has  "soft: the one line"                  'Coordinator at 320k / soft 250k: rotate now (procedure handover.md, then a replacement)' "$out"
has  "soft: UserPromptSubmit context"      '"hookEventName":"UserPromptSubmit","additionalContext"' "$out"
none "soft: Stop does not block"           "$(stop c-soft)"
has  "soft: the line repeats next turn"    'Coordinator at 320k / soft 250k: rotate now' "$(prompt c-soft)"
lacks "soft, just active: no idle line"   'idle' "$out"
reg c-idle; LAST_AT=2026-01-01T00:01:00Z transcript c-idle 320000
out="$(prompt c-idle)"
has  "soft, idle past the cache: rotate rather than resume" 'rotate now (procedure handover.md, then a replacement); idle ' "$out"
has  "idle line: 5-min cache, a reminder" '-min prompt cache' "$out"
has  "idle line: not a block" 'a reminder, not a block' "$out"
none "soft, idle: Stop does not block"     "$(stop c-idle)"
reg c-idle1h; LAST_AT="$(date -u -v-30M +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d '30 min ago' +%Y-%m-%dT%H:%M:%SZ)" CACHE_1H=500 transcript c-idle1h 320000
lacks "1-hour cache, idle 30 min: no idle line" 'idle' "$(prompt c-idle1h)"
reg c-idle5; LAST_AT="$(date -u -v-30M +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d '30 min ago' +%Y-%m-%dT%H:%M:%SZ)" transcript c-idle5 320000
has  "5-min cache, idle 30 min: idle line" 'past the 5-min prompt cache' "$(prompt c-idle5)"
reg c-idle-hard; LAST_AT=2026-01-01T00:01:00Z transcript c-idle-hard 460000
out="$(prompt c-idle-hard)"
has  "hard, idle: the hard line"           'rotate in this turn' "$out"
lacks "hard, idle: no reminder suffix"     'a reminder, not a block' "$out"
reg c-under; transcript c-under 249999
none "249999: ok, no output"               "$(prompt c-under)$(stop c-under)"
reg c-at;    transcript c-at 250000
has  "250k: soft line"                     'Coordinator at 250k / soft 250k: rotate now' "$(prompt c-at)"
none "250k: no Stop output"                "$(stop c-at)"
reg c-top;   transcript c-top 449999
none "just under hard: no Stop output"     "$(stop c-top)"
out="$(prompt c-hard)"
has  "hard: prompt line says this turn"    'Coordinator at 460k / hard 450k: rotate in this turn' "$out"
out="$(stop c-hard)"
has  "hard: Stop blocks"                   '"decision":"block"' "$out"
has  "hard: names the handover file"       'coordination/handover/coordinator.md' "$out"
has  "hard: Remote Control also adds the owner-queue item" 'also make the first Owner queue item of COORDINATION.md' "$out"
has  "hard: 2nd block in the turn"         '"decision":"block"' "$(stop c-hard true)"
has  "hard: 3rd block in the turn"         '"decision":"block"' "$(stop c-hard true)"
rm -f "$COORDINATOR_HOME/give-ups.log"
out="$(stop c-hard true)"
has  "hard: after 3 blocks, let through"   '"systemMessage"' "$out"
lacks "hard: ... and not blocked"          '"decision":"block"' "$out"
[[ "$(stop c-hard true)" == "$out" ]] && ok "hard: 5th stop let through, same text" || bad "hard: 5th stop differs"
gl="$(cat "$COORDINATOR_HOME/give-ups.log" 2>/dev/null)"
[[ "$gl" =~ ^[0-9T:-]+Z\ rotation-guard\ c-hard\ 460k$ ]] && ok "hard: one give-up line (#153)" || bad "hard: give-up log" "$gl"
has  "hard: next turn blocks again"        '"decision":"block"' "$(stop c-hard false)"

echo "--- PROFILE Budgets"
printf '# Profile\n\n## 7. Budgets\n\n- Coordinator: soft 300k, hard 450k.\n' >"$L/coordination/PROFILE.md"
reg c-own; transcript c-own 260000
none "profile: its own soft 300k wins over the default" "$(prompt c-own)$(stop c-own)"
printf '# Profile\n\n## 7. Budgets\n\n- Context, soft: 250k. Hard: 400k. Coordinator: soft 200k, hard 260k.\n' >"$L/coordination/PROFILE.md"
reg c-prof; transcript c-prof 230000
has  "profile: 230k is past the coordinator's 200k" 'Coordinator at 230k / soft 200k' "$(prompt c-prof)"
transcript c-prof 270000
has  "profile: 270k is past its hard 260k"          '"decision":"block"' "$(stop c-prof)"
chmod 000 "$L/coordination/PROFILE.md"
if [[ -r "$L/coordination/PROFILE.md" ]]; then ok "unreadable profile: skipped (running as root)"
else transcript c-prof 240000; none "unreadable profile: kit defaults (240k is ok)" "$(prompt c-prof)"; fi
chmod 644 "$L/coordination/PROFILE.md"; rm -f "$L/coordination/PROFILE.md"

echo "--- turns the owner did not start"
reg c-peer; transcript c-peer 460000 "" '{"type":"user","uuid":"u-2","origin":{"kind":"task-notification"},"message":{"role":"user","content":"<task-notification>\n<task-id>x</task-id>\n</task-notification>"}}'
none "task-notification turn: no block"    "$(stop c-peer)"
reg c-peer2; transcript c-peer2 460000 "" '{"type":"user","uuid":"u-2","message":{"role":"user","content":"<cross-session-message from=\"a\">PR ready: #3</cross-session-message>"}}'
none "peer message turn (no origin): no block" "$(stop c-peer2)"
none "prompt hook: task-notification text is silent" "$(prompt c-hard '<task-notification>done</task-notification>')"
reg c-tool; transcript c-tool 460000 "" '{"type":"user","uuid":"u-tool","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"t9","content":"x"}]}}' '{"type":"user","uuid":"u-fb","isMeta":true,"message":{"role":"user","content":"Stop hook feedback: x"}}'
has  "tool results and hook feedback keep the owner turn" '"decision":"block"' "$(stop c-tool)"

echo "--- background subagents"
launch='{"type":"assistant","message":{"content":[{"type":"tool_use","id":"toolu_A","name":"Agent","input":{"subagent_type":"coordinator:reviewer","description":"Review PR 12","run_in_background":true}}]}}'
launched='{"type":"user","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"toolu_A","content":[{"type":"text","text":"Async agent launched successfully.\nagentId: a123 (internal ID)"}]}]}}'
reg c-sub; transcript c-sub 460000 "" "$launch" "$launched"
out="$(prompt c-sub)"
has  "subagent: prompt line says wait"     'first wait for the background subagent(s) still running: coordinator:reviewer: Review PR 12' "$out"
out="$(stop c-sub)"
has  "subagent: first stop blocks"         '"decision":"block"' "$out"
has  "subagent: block names it"            'coordinator:reviewer: Review PR 12' "$out"
has  "subagent: handover alternative"      'running: <agent>, <task>' "$out"
out="$(stop c-sub true)"
has  "subagent: next stop let through"     'Stop let through to wait for them' "$out"
lacks "subagent: ... not blocked"          '"decision":"block"' "$out"
reg c-soft-sub; transcript c-soft-sub 320000 "" "$launch" "$launched"
has  "subagent at soft: wait line"         'rotate now (procedure handover.md, then a replacement); first wait for' "$(prompt c-soft-sub)"
notif='{"type":"queue-operation","operation":"enqueue","content":"<task-notification>\n<task-id>a123</task-id>\n<status>completed</status>\n</task-notification>"}'
reg c-subdone; transcript c-subdone 460000 "" "$launch" "$launched" "$notif"
lacks "subagent reported: no wait line"    'first wait' "$(prompt c-subdone)"
has  "subagent reported: plain block"      '"decision":"block"' "$(stop c-subdone true)"
fg='{"type":"user","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"toolu_A","content":"Review: approve"}]}}'
reg c-fg; transcript c-fg 320000 "" "$launch" "$fg"
lacks "foreground subagent: not running"   'first wait' "$(prompt c-fg)"
fgbg='{"type":"user","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"toolu_A","content":[{"type":"text","text":"Review done. agentId: a777 ran the checks in the background shell; verdict approve."}]}]}}'
reg c-fgbg; transcript c-fgbg 460000 "" "$launch" "$fgbg"
lacks "foreground result with agentId and \"background\": not running (prompt)" 'first wait' "$(prompt c-fgbg)"
lacks "... and the Stop block does not name it"  'still running' "$(stop c-fgbg)"

echo "--- merge in flight"
reg c-merge; transcript c-merge 460000
. "$hooks/lib.sh"; pending_add c-merge o/r#7
out="$(stop c-merge)"
has  "pending Next: let through once"      'merge in flight (pending Next for o/r#7)' "$out"
lacks "pending Next: ... not blocked"      '"decision":"block"' "$out"
has  "pending Next: same turn still through" 'merge in flight' "$(stop c-merge)"
transcript c-merge 460000 "" '{"type":"user","uuid":"u-owner-2","origin":{"kind":"human"},"message":{"role":"user","content":"next?"}}'
has  "pending Next: next owner turn blocks" '"decision":"block"' "$(stop c-merge)"
ciw='{"type":"assistant","message":{"content":[{"type":"tool_use","id":"toolu_C","name":"Bash","input":{"command":"bash /x/scripts/ci-watch.sh o/r 7 abc","run_in_background":true}}]}}'
ciwr='{"type":"user","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"toolu_C","content":"Command running in background with ID: bxyz. Output is being written to: /tmp/x"}]}}'
reg c-ci; transcript c-ci 460000 "" "$ciw" "$ciwr"
has  "ci-watch running: let through once"  'ci-watch running' "$(stop c-ci)"
reg c-cidone; transcript c-cidone 460000 "" "$ciw" "$ciwr" '{"type":"user","origin":{"kind":"task-notification"},"message":{"role":"user","content":"<task-notification>\n<task-id>bxyz</task-id>\n<tool-use-id>toolu_C</tool-use-id>\n</task-notification>"}}' '{"type":"user","uuid":"u-owner-3","origin":{"kind":"human"},"message":{"role":"user","content":"go"}}'
has  "ci-watch ended: blocks"              '"decision":"block"' "$(stop c-cidone)"

echo "--- the ways out"
reg c-ho; transcript c-ho 460000
has  "before the handover: blocks"         '"decision":"block"' "$(stop c-ho)"
echo "# Handover" >"$L/coordination/handover/coordinator.md"
git -C "$L" add -A; git -C "$L" commit -qm handover
none "handover committed: stop allowed"    "$(stop c-ho)"
reg c-old; transcript c-old 460000 "2099-01-01T00:00:00.000Z"
has  "handover from before the session does not count" '"decision":"block"' "$(stop c-old)"
git -C "$L" rm -q "$L/coordination/handover/coordinator.md"; git -C "$L" commit -qm rm
none "handover deleted again: not counted" "$(transcript c-ho2 460000; reg c-ho2; stop c-ho2 | grep -v '"decision":"block"' || true)"
# Remote Control: a rotation item first in the Owner queue never lifts the block by itself.
reg c-rc; transcript c-rc 460000
printf '# Ledger\n\n## Owner queue (in order)\n\n1. Rotate the coordinator (460k, past hard): start a fresh session from the handover.\n2. Approve the release.\n' >"$L/COORDINATION.md"
git -C "$L" commit -qam rotate
has  "owner-queue rotation item without a handover: blocks" '"decision":"block"' "$(stop c-rc)"
reg c-next; transcript c-next 460000 "2099-01-01T00:00:00.000Z"
has  "owner-queue item left by an earlier session: blocks" '"decision":"block"' "$(stop c-next)"
mkdir -p "$L/coordination/handover"; echo "# Handover" >"$L/coordination/handover/coordinator.md"; git -C "$L" add -A; git -C "$L" commit -qm "handover + rotation item"
none "owner-queue item together with the handover: stop allowed" "$(stop c-rc)"
has  "... but not for the next session (both from before it)" '"decision":"block"' "$(stop c-next)"
git -C "$L" rm -q "$L/coordination/handover/coordinator.md"; git -C "$L" commit -qm rm-rc
has  "the block text says also, with the handover" 'also make the first Owner queue item' "$(stop c-rc)"

echo "--- fail-open"
reg c-garb; printf 'not json\n{"type":"assistant"\n' >"$(tp c-garb)"
none "garbage transcript: silent"          "$(prompt c-garb)$(stop c-garb)"
reg c-none
none "no transcript: silent"               "$(printf '{"session_id":"c-none","hook_event_name":"Stop"}' | bash "$hooks/rotation-guard.sh" stop)"
nopy="$w/nopy"; mkdir -p "$nopy"
for c in bash cat sed head awk git grep mkdir rm env tr paste dirname date jq; do
  p="$(command -v "$c" 2>/dev/null)" && ln -sf "$p" "$nopy/$c"
done
none "no python3: silent"                  "$(printf '{"session_id":"c-hard","transcript_path":"%s","hook_event_name":"Stop","stop_hook_active":false}' "$(tp c-hard)" | PATH="$nopy" bash "$hooks/rotation-guard.sh" stop)"
none "bad session id: silent"              "$(printf '{"session_id":"../x","hook_event_name":"Stop"}' | bash "$hooks/rotation-guard.sh" stop)"
rm -rf "$w/gone"; mkdir "$w/gone"; bash "$root/plugins/coordinator/scripts/register.sh" c-gone "$w/gone" >/dev/null 2>&1; rmdir "$w/gone"; transcript c-gone 460000
none "ledger folder gone: silent"          "$(stop c-gone)"
none "unknown event: silent"               "$(printf '{"session_id":"c-hard","hook_event_name":"PreToolUse"}' | bash "$hooks/rotation-guard.sh")"
failpy="$w/failpy"; mkdir -p "$failpy"; realpy="$(command -v python3)"
printf '#!/bin/bash\n# the transcript scan (python3 -I - <transcript>) fails; check-context.sh still runs\n[[ $# -eq 3 ]] && exit 1\nexec "%s" "$@"\n' "$realpy" >"$failpy/python3"; chmod +x "$failpy/python3"
none "failed transcript scan: Stop fails open" "$(PATH="$failpy:$PATH" stop c-hard)"
has  "failed transcript scan: prompt line still given" 'rotate in this turn' "$(PATH="$failpy:$PATH" prompt c-hard)"
reg c-noid
{ printf '{"type":"user","origin":{"kind":"human"},"message":{"role":"user","content":"go"}}\n'
  printf '{"type":"assistant","message":{"usage":{"input_tokens":460000}}}\n'; } >"$(tp c-noid)"
pending_add c-noid o/r#21
has  "no turn id + pending Next: no let-through, blocks" '"decision":"block"' "$(stop c-noid)"
has  "no turn id + pending Next: next stop blocks too"   '"decision":"block"' "$(stop c-noid)"
COORDINATOR_NO_JQ=1 has "python3 JSON path: same block" '"decision":"block"' "$(COORDINATOR_NO_JQ=1 stop c-hard)"

echo "--- Antigravity"
agt() { # cid tokens
  mkdir -p "$w/brain/$1/.system_generated/logs"
  { printf '{"step_index":0,"source":"USER_EXPLICIT","type":"USER_INPUT","content":"hi"}\n'
    printf '{"step_index":1,"source":"MODEL","type":"PLANNER_RESPONSE","input_tokens":10,"cache_read_tokens":%d}\n' $(($2 - 10)); } \
    >"$w/brain/$1/.system_generated/logs/transcript.jsonl"
}
reg ag-ok; agt ag-ok 100000; reg ag-soft; agt ag-soft 320000; reg ag-hard; agt ag-hard 460000
agp() { printf '{"conversationId":"%s","hookEventName":"PreInvocation","lastUserInput":"status?"}' "$1" | bash "$hooks/rotation-guard.sh" prompt; }
ags() { printf '{"conversationId":"%s","hookEventName":"Stop","continuationActive":%s}' "$1" "${2:-false}" | bash "$hooks/rotation-guard.sh" stop; }
has  "AG ok: neutral prompt answer"        '{}' "$(agp ag-ok)"
has  "AG ok: neutral stop answer"          '{"decision":"stop"}' "$(ags ag-ok)"
out="$(agp ag-soft)"
has  "AG soft: same line, injectSteps"     '{"injectSteps":[{"systemMessage":{"systemMessage":"Coordinator at 320k / soft 250k: rotate now (procedure handover.md, then a replacement)"}}]}' "$out"
has  "AG hard: Stop continues (blocks)"    '"decision":"continue"' "$(ags ag-hard)"
mkdir -p "$L/coordination/handover"; echo "# Handover" >"$L/coordination/handover/coordinator.md"; git -C "$L" add -A; git -C "$L" commit -qm ho2
has  "AG hard + handover since registration: stop" '{"decision":"stop"}' "$(ags ag-hard)"
git -C "$L" rm -q "$L/coordination/handover/coordinator.md"; git -C "$L" commit -qm rm2
reg ag-hard2; agt ag-hard2 460000; pending_add ag-hard2 o/r#9
chain() { printf '{"conversationId":"%s","hookEventName":"%s","lastUserInput":"PR ready: https://github.com/o/r/pull/9","continuationActive":false}' "$1" "$2" | bash "$hooks/ag-chain.sh" "$3" "${@:4}"; }
out="$(chain ag-hard2 Stop stop next-guard.sh rotation-guard.sh:stop)"
has  "ag-chain stop: next-guard's block wins" 'still need the author told' "$out"
has  "ag-chain stop: one decision"         '"decision":"continue"' "$out"
has  "ag-chain stop: rotation block when next-guard is quiet" 'rotate in this turn' "$(chain ag-hard Stop stop next-guard.sh rotation-guard.sh:stop)"
has  "ag-chain stop: neutral when all quiet" '{"decision":"stop"}' "$(chain ag-ok Stop stop next-guard.sh rotation-guard.sh:stop)"
out="$(chain ag-soft PreInvocation prompt ci-watch-reminder.sh rotation-guard.sh:prompt)"
has  "ag-chain prompt: CI watch step"      'ci-watch.sh' "$out"
has  "ag-chain prompt: rotation step"      'rotate now' "$out"
python3 -I -c 'import json,sys; d=json.loads(sys.argv[1]); assert len(d["injectSteps"]) == 2' "$out" && ok "ag-chain prompt: valid JSON, two steps" || bad "ag-chain prompt JSON" "$out"
has  "ag-chain prompt: {} when quiet"      '{}' "$(printf '{"conversationId":"ag-ok","hookEventName":"PreInvocation","lastUserInput":"hi"}' | bash "$hooks/ag-chain.sh" prompt ci-watch-reminder.sh rotation-guard.sh:prompt)"
none "ag-chain: unknown hook names skipped" "$(printf '{}' | bash "$hooks/ag-chain.sh" prompt '../x.sh' | tr -d '{}\n')"

echo "--- next-guard and rotation-guard out of phase (#84): the caps hold within the turn"
# One turn on a running coordinator: both Stop hooks on each stop, blocked while either blocks.
# turn_cc|turn_ag <sid> <event> [stop fields of the continued stops]: <event> runs after the
# first blocked stop. Prints "<stops> <rotation blocks>r <next blocks>n", "TRAPPED" at 16 stops.
merge_now() { pending_add "$1" "${2:-o/r#84}"; }
cross_hard() { if [[ "$1" == ag-* ]]; then agt "$1" 460000; else transcript "$1" 460000 "" "$owner2"; fi; }
nothing() { :; }
owner2='{"type":"user","uuid":"u-owner-2","origin":{"kind":"human"},"message":{"role":"user","content":"go on"}}'
turn_cc() {
  local i in r n rb=0 nb=0 act=false
  for ((i = 1; i <= 16; i++)); do
    in="$(printf '{"session_id":"%s","transcript_path":"%s","hook_event_name":"Stop","stop_hook_active":%s}' "$1" "$(tp "$1")" "$act")"
    n="$(printf '%s' "$in" | bash "$hooks/next-guard.sh")"; r="$(printf '%s' "$in" | bash "$hooks/rotation-guard.sh" stop)"
    [[ "$n" == *'"decision":"block"'* ]] && nb=$((nb+1))
    [[ "$r" == *'"decision":"block"'* ]] && rb=$((rb+1))
    [[ "$n$r" == *'"decision":"block"'* ]] || { echo "$i ${rb}r ${nb}n"; return; }
    (( i == 1 )) && "$2" "$1"
    act=true
  done
  echo "TRAPPED ${rb}r ${nb}n"
}
turn_ag() { # through ag-chain.sh, as hooks.json runs it; only the number of stops is visible
  local i o f='"continuationActive":false'
  for ((i = 1; i <= 16; i++)); do
    o="$(printf '{"conversationId":"%s","hookEventName":"Stop",%s}' "$1" "$f" | bash "$hooks/ag-chain.sh" stop next-guard.sh rotation-guard.sh:stop report-guard.sh)"
    [[ "$o" == *'"decision":"continue"'* ]] || { echo "$i"; return; }
    (( i == 1 )) && "$2" "$1"
    f="${3:-\"continuationActive\":true}"; f="${f//@/$i}"
  done
  echo TRAPPED
}
eq() { [[ "$2" == "$3" ]] && ok "$1" || bad "$1 (want: $2)" "$3"; }
st() { printf '%s' "$COORDINATOR_HOME/state/$1"; }
stale() { mkdir -p "$(st "$1")"; echo u-owner-0 >"$(st "$1")/rotation-letthrough"; }

reg o-fresh; transcript o-fresh 460000 "" "$owner2"
eq   "merge after the first rotation block, no let-through file" "5 1r 3n" "$(turn_cc o-fresh merge_now)"
reg o-stale; transcript o-stale 460000 "" "$owner2"; stale o-stale
eq   "... with a stale let-through file: turn ends"   "5 3r 3n" "$(turn_cc o-stale merge_now)"
eq   "... the next turn has the full caps again"      "4 3r 3n" "$(turn_cc o-stale nothing)"
for v in fresh stale; do
  reg "o-x$v"; transcript "o-x$v" 320000 "" "$owner2"; [[ $v == stale ]] && stale "o-x$v"; merge_now "o-x$v"
  want="4 0r 3n"; [[ $v == stale ]] && want="5 3r 3n"
  eq "past hard after the first Next block, let-through $v: turn ends" "$want" "$(turn_cc "o-x$v" cross_hard)"
done
stale o-stale
eq   "same with the python3 JSON path" "4 3r 3n" "$(export COORDINATOR_NO_JQ=1; turn_cc o-stale nothing)"
# A cap used up in one turn never counts in the next, whatever its first stop was.
reg o-left; transcript o-left 460000 "" "$owner2"; turn_cc o-left nothing >/dev/null
transcript o-left 320000 "" "$owner2"; none "next turn: first stop below hard" "$(stop o-left false)"
transcript o-left 460000 "" "$owner2"
has  "... past hard at its second stop: full cap (blocks)" '"decision":"block"' "$(stop o-left true)"
echo 3 >"$(st o-left)/stop-blocks"
printf '{"session_id":"o-left","stop_hook_active":false}' | bash "$hooks/next-guard.sh" >/dev/null
[[ ! -f "$(st o-left)/stop-blocks" ]] && ok "next-guard: first stop of a turn clears an old count, also with nothing pending" || bad "old stop-blocks kept"

for v in fresh stale; do
  reg "ag-o$v"; agt "ag-o$v" 460000; [[ $v == stale ]] && stale "ag-o$v"
  eq "ag-chain: merge after the first block, let-through $v: turn ends" 5 "$(turn_ag "ag-o$v" merge_now)"
  eq "ag-chain: ... the next turn has the full caps again ($v)" 4 "$(turn_ag "ag-o$v" nothing)"
  reg "ag-x$v"; agt "ag-x$v" 320000; [[ $v == stale ]] && stale "ag-x$v"; merge_now "ag-x$v"
  eq "ag-chain: past hard after the first Next block, let-through $v: turn ends" 5 "$(turn_ag "ag-x$v" cross_hard)"
done
reg ag-num; agt ag-num 460000
eq   "ag-chain: no continuationActive, executionNum counts" 5 "$(turn_ag ag-num merge_now '"executionNum":@')"
echo 3 >"$(st ag-num)/rotation-blocks"
has  "ag: executionNum 0 is the first stop of a turn" '"decision":"continue"' "$(printf '{"conversationId":"ag-num","hookEventName":"Stop","executionNum":0}' | bash "$hooks/rotation-guard.sh" stop)"
echo 3 >"$(st ag-num)/rotation-blocks"
has  "ag: continuationActive false wins over executionNum" '"decision":"continue"' "$(printf '{"conversationId":"ag-num","hookEventName":"Stop","executionNum":4,"continuationActive":false}' | bash "$hooks/rotation-guard.sh" stop)"

echo "$pass passed, $failn failed"
[[ $failn -eq 0 ]]
