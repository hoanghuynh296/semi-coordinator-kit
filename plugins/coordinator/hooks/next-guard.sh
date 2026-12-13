#!/usr/bin/env bash
# Stop hook. While a registered coordinator has merged a PR without sending its author
# "PR #N merged. Next: ..." (merge-reminder.sh records it, next-sent.sh clears it), the end of
# the turn is blocked with a reason naming each PR and the message format.
# No endless loop: at most MAX_BLOCKS (default 3, env COORDINATOR_NEXT_MAX_BLOCKS) blocks in
# one turn (turn_blocks in lib.sh; a PR merged during the turn starts the count again); after that
# every stop of the turn is allowed with a warning, also when another Stop hook blocks it, and the
# next turn blocks again. Unregistered sessions: no output.
set -u

# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"

plugin="$(cd "$(dirname "$0")/.." && pwd -P)"
input="$(cat)"
sid="$(hook_sid "$input")" || exit 0
ag=0; is_antigravity "$input" && ag=1
silent() { (( ag )) && printf '{"decision":"stop"}\n'; exit 0; }
registration_file "$sid" >/dev/null || silent
d="$(state_dir "$sid")" || silent
count="$(turn_blocks "$input" "$d/stop-blocks")"
pending="$(pending_keys "$sid")"
[[ -n "$pending" ]] || silent

max="${COORDINATOR_NEXT_MAX_BLOCKS:-3}"
[[ "$max" =~ ^[0-9]+$ ]] || max=3

prs=""; lines=""
while read -r key; do
  [[ -n "$key" ]] || continue
  prs+="$key, "
  lines+=" - $key: send its author \"PR #${key##*#} merged. Next: <issue | handover | stand by | done>\" (a per-issue agent meeting the strict conditions: \"Next: #<m> (same session)\"; or \"PR $key merged. Next: ...\")."
done <<<"$pending"
prs="${prs%, }"

if (( count >= max )); then
  if (( count == max )); then  # the give-up is logged once per turn (#153)
    give_up next-guard "$sid" "$(printf '%s' "$prs" | tr -d ' ')"
    echo $((max + 1)) >"$d/stop-blocks" 2>/dev/null || true
  fi
  msg="Coordinator: ${prs} merged without a Next message to the author; the agent is waiting and will stay idle. Stop allowed after ${max} blocks. Send it next turn, or clear it with scripts/next-clear.sh and a reason."
  if (( ag )); then
    printf '{"decision":"stop","reason":%s}\n' "$(json_string "$msg")"
  else
    printf '{"systemMessage":%s}\n' "$(json_string "$msg")"
  fi
  exit 0
fi
echo $((count + 1)) >"$d/stop-blocks"
reason="Coordinator: merged PR(s) ${prs} still need the author told what is next (review-merge.md, step 9). The agent waits after \"PR ready\" and runs only when a message arrives.${lines} Read the author's context first (mcp__ccd_session_mgmt__get_usage or scripts/check-context.sh): past the hard limit, Next: handover; at or past the soft limit with further work for it, ask the owner (keep this session for it, or hand over) with the context figure, and with no owner in the turn send Next: stand by and add one owner-queue line; at or past soft with no further work, Next: handover; below soft, a per-issue agent, Next: done (then archive it) unless step 9 allows the same session; otherwise the next issue, or stand by. Send it with SendMessage (or send_message / swarm) to the author's session by name. If the author can no longer receive a message (session archived or deleted), clear it with a reason the ledger keeps: bash \"${plugin}/scripts/next-clear.sh\" ${sid} <owner/repo#N> \"<reason>\"."
if (( ag )); then
  printf '{"decision":"continue","reason":%s}\n' "$(json_string "$reason")"
else
  printf '{"decision":"block","reason":%s}\n' "$(json_string "$reason")"
fi
