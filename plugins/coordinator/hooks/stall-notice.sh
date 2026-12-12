#!/usr/bin/env bash
# Stall notice (#59). UserPromptSubmit (Claude Code) / PreInvocation via ag-chain.sh (Antigravity).
# In a registered coordinator with unit dirs, at most every COORDINATOR_STALL_EVERY seconds
# (default 900; state/<sid>/stall-checked) it runs scripts/stall-check.sh --quiet over those
# units with the ledger, under an 8 s deadline, and passes on all its ASK and OWNER lines (a run
# the deadline kills shows and records nothing):
#   "Stall check: ASK <unit> <branch> ...; OWNER ... . ASK: send that worker ONE message ... "
# Everything else, and any error: no output (Antigravity: {}). Local git only, no network.
# COORDINATOR_STALL_CHECK=off switches it off.
set -u
exec 2>/dev/null   # silent on every error, also bash's "Terminated" for the reaped deadline watcher
# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"
input="$(cat)"
ag=0; is_antigravity "$input" && ag=1
silent() { (( ag )) && printf '{}\n'; exit 0; }
[[ "${COORDINATOR_STALL_CHECK:-}" == off ]] && silent
sid="$(hook_sid "$input")" || silent
reg="$(registration_file "$sid")" || silent
ledger="$(reg_value "$reg" ledger)"
units=()
while IFS= read -r u; do [[ -n "$u" && -d "$u" ]] && units+=("$u"); done <<EOF
$(reg_values "$reg" unit)
EOF
[[ ${#units[@]} -gt 0 ]] || silent
d="$(state_dir "$sid")" || silent
now="$(date +%s)"; every="${COORDINATOR_STALL_EVERY:-900}"; [[ "$every" =~ ^[0-9]+$ ]] || every=900
last="$(cat "$d/stall-checked" 2>/dev/null)"; [[ "$last" =~ ^[0-9]+$ ]] || last=0
(( now - last >= every )) || silent
printf '%s\n' "$now" >"$d/stall-checked" 2>/dev/null || silent

out="$d/stall-out.$$"
args=(--quiet); [[ -n "$ledger" && -d "$ledger" ]] && args+=(--ledger "$ledger")
bash "$(dirname "$0")/../scripts/stall-check.sh" "${args[@]}" "${units[@]}" >"$out" 2>/dev/null &
pid=$!
( sleep "${COORDINATOR_STALL_TIMEOUT:-8}"; kill "$pid" 2>/dev/null ) >/dev/null 2>&1 &
watch=$!
wait "$pid" 2>/dev/null; rc=$?
kill "$watch" 2>/dev/null
lines="$(grep -E '^(ASK|OWNER) ' "$out" 2>/dev/null | paste -sd '|' - | sed 's/|/ | /g')"
rm -f "$out"
[[ $rc -eq 0 && -n "$lines" ]] || silent
msg="Stall check: $lines. ASK: send that worker ONE message (commit and push the work, then report \"PR ready:\" or \"blocked:\"). OWNER: no answer since the ask: add one Owner queue line: Stalled: <worker>, <unit> <branch>, <n> uncommitted / <m> unpushed."
if (( ag )); then
  printf '{"injectSteps":[{"systemMessage":{"systemMessage":%s}}]}\n' "$(json_string "$msg")"
else
  printf '%s\n' "$msg"
fi
