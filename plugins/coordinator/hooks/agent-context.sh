#!/usr/bin/env bash
# Agent context warning (#197, spec #196 invariants 3, 5, 6). UserPromptSubmit / PreInvocation
# hook of an agent session: past soft the owner decides (keep this session or rotate), so the
# agent is told, with numbers, to ask; past hard the rule is today's (stop, handover, rotate).
# Never blocks. Acts only in an agent session as report-guard.sh detects one:
#   - the repo has `git config coordinator.reportTo "Coordinator: <project>"`, and
#   - the session is not a registered coordinator, and
#   - a user message of its transcript (never an attachment, never a tool result) holds the
#     brief's line "Your coordinator is the session **Coordinator: <project>**", or it has sent
#     a report already (report-sent.sh).
# Thresholds: the brief's own ("Past <N>k (soft)", "<N>k (hard)" in the
# first message that holds the coordinator line), else the kit defaults 250k / 400k; a missing
# one alone is defaulted while soft < hard holds. Context: scripts/check-context.sh, measured
# first. The brief is read once, at 100k or more (the lowest soft check-context.sh gives: half
# a 200k window; a lower brief soft warns from 100k), and its figures are kept in the state.
# Only on owner-started prompts (the notice filter of rotation-guard.sh); a warning counts as
# given only once printed. State, created only for a detected agent:
# $COORDINATOR_HOME/state/<session>/agent-context, "<soft> <hard> [soft|mid]".
#   below soft             nothing; the state resets (compaction brings context back down)
#   soft .. midpoint       the first owner turn: one soft line
#   midpoint .. hard       the first owner turn past the midpoint: one midpoint line (a jump
#                          straight past the midpoint gives only this line)
#   at or past hard        one hard line on every owner turn
# Fails open: no python3, no transcript, unreadable figures, any error -> no output (on
# Antigravity {}). COORDINATOR_AGENT_CONTEXT=off switches it off.
set -u

# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"

here="$(cd "$(dirname "$0")" && pwd -P)"
plugin="$(cd "$here/.." && pwd -P)"
input="$(cat)"
ag=0; is_antigravity "$input" && ag=1
silent() { (( ag )) && printf '{}\n'; exit 0; }
[[ "${COORDINATOR_AGENT_CONTEXT:-}" == off ]] && silent
# Owner-started prompts only (the notice filter of rotation-guard.sh).
text="$(json_get "$input" prompt)"; [[ -z "$text" ]] && text="$(json_get "$input" lastUserInput)"
[[ "$text" =~ ^[[:space:]]*\<(task-notification|cross-session-message|side-sessions-event|ci-monitor-event) ]] && silent
sid="$(hook_sid "$input")" || silent
registration_file "$sid" >/dev/null && silent

dir="$(json_get "$input" cwd)"
[[ -z "$dir" ]] && dir="$(json_get "$input" workspacePaths.0)"
[[ -n "$dir" && -d "$dir" ]] || dir="$PWD"
top="$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)" || silent
to="$(git -C "$top" config --get coordinator.reportTo 2>/dev/null)" || silent
[[ -n "$to" ]] || silent
command -v python3 >/dev/null 2>&1 || silent

# The transcript, as report-guard.sh finds it.
tr="$(json_get "$input" transcript_path)"
if [[ -z "$tr" || ! -f "$tr" ]]; then
  tr="${ANTIGRAVITY_BRAIN_DIR:-$HOME/.gemini/antigravity/brain}/$sid/.system_generated/logs/transcript.jsonl"
  if [[ ! -f "$tr" ]]; then
    tr=""
    for f in "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects"/*/"$sid".jsonl; do [[ -f "$f" ]] && { tr="$f"; break; }; done
  fi
fi
[[ -n "$tr" && -f "$tr" ]] || silent
[[ "$sid" =~ ^[A-Za-z0-9_-]+$ ]] || silent
st="$COORD_HOME/state/$sid/agent-context"

# Measure first: tokens only (the thresholds are this hook's, not check-context.sh's).
line="$(env -u CONTEXT_WINDOW -u SOFT_AT -u HARD_AT -u ROTATE_AT bash "$plugin/scripts/check-context.sh" \
  --role agent --porcelain "$tr" 2>/dev/null)" || silent
read -r _ ctx _ <<<"$line"
[[ "$ctx" =~ ^[0-9]+$ ]] || silent
soft=""; hard=""; prev=""
[[ -f "$st" ]] && read -r soft hard prev _ <"$st" 2>/dev/null
if [[ "$soft" =~ ^[0-9]+$ && "$hard" =~ ^[0-9]+$ ]] && (( soft > 0 && soft < hard )); then
  # A detected agent with its figures kept: below soft the stage resets.
  if (( ctx < soft )); then
    [[ -n "$prev" ]] && { echo "$soft $hard" >"$st" 2>/dev/null || true; }
    silent
  fi
else
  prev=""
  (( ctx < 100000 )) && silent
  sent=0; [[ -s "$COORD_HOME/state/$sid/reports" ]] && sent=1
  # One pass: is this an agent of that coordinator (the brief's line, as report-guard.sh reads
  # it), and the figures of its first brief message. Prints "<soft> <hard>" (0: not found).
  # The source is read outside $( ): bash 3.2 misparses a quote in a heredoc inside one.
  py=""; IFS= read -r -d '' py <<'PY' || true
import json, re, sys
n = re.escape(sys.argv[2])   # bold as in the brief template, or plain and ending the clause
pat = re.compile(r"Your coordinator is the session (?:\*\*" + n + r"\*\*|" + n + r"(?=[;.,)]|[ \t]*$))", re.M)
soft_re = re.compile(r"\bPast <?(\d+)k>? \(soft\)")
hard_re = re.compile(r"(?<!\w)<?(\d+)k>? \(hard\)")
def text_of(c):   # a user message's own text; None for tool results
    if isinstance(c, str):
        return c
    if isinstance(c, list):
        if any(isinstance(b, dict) and b.get("type") == "tool_result" for b in c):
            return None
        return "\n".join(b.get("text", "") for b in c if isinstance(b, dict) and b.get("type") == "text")
    return None
agent, soft, hard, brief = sys.argv[3] == "1", 0, 0, False
with open(sys.argv[1], encoding="utf-8", errors="replace") as fh:
    for line in fh:
        try:
            r = json.loads(line)
        except ValueError:
            continue
        if not isinstance(r, dict):
            continue
        t = None
        if r.get("type") == "user" and not r.get("isMeta") and not r.get("isSidechain"):
            m = r.get("message")
            t = text_of(m.get("content")) if isinstance(m, dict) else None
        elif r.get("type") == "USER_INPUT":   # Antigravity
            t = r.get("content") if isinstance(r.get("content"), str) else None
        if t and pat.search(t):
            agent = True
            if not brief:
                brief = True
                s, h = soft_re.search(t), hard_re.search(t)
                soft = int(s.group(1)) * 1000 if s else 0
                hard = int(h.group(1)) * 1000 if h else 0
if not agent:
    sys.exit(1)
print(soft, hard)
PY
  figs="$(python3 -I -c "$py" "$tr" "$to" "$sent" 2>/dev/null)" || silent
  read -r soft hard _ <<<"$figs"
  [[ "$soft" =~ ^[0-9]+$ && "$hard" =~ ^[0-9]+$ ]] || silent
  (( soft > 0 )) || soft=250000
  (( hard > 0 )) || hard=400000
  (( soft < hard )) || { soft=250000; hard=400000; }
  state_dir "$sid" >/dev/null || silent
  echo "$soft $hard" >"$st" 2>/dev/null || silent
  (( ctx < soft )) && silent
fi
mid=$(( (soft + hard) / 2 ))
k() { echo "$(( $1 / 1000 ))k"; }
figures="soft $(k "$soft"), hard $(k "$hard")"
next=""
if (( ctx >= hard )); then
  msg="Agent at $(k "$ctx") / hard $(k "$hard"): stop at the next safe point (commit, push), write the handover (done, left in order, decisions, commands to re-run, traps; per-issue units: into the PR), report \"blocked: rotate\" (unit-brief rule 12)."
elif (( ctx >= mid )); then
  [[ "$prev" == mid ]] && silent
  msg="Agent at $(k "$ctx"), past the midpoint $(k "$mid") of $figures: ask the owner again, with these figures and that each further call re-reads your whole context: go on here, or rotate. Their answer decides; no answer: finish the current issue, take no new one (unit-brief rule 12)."
  next=mid
else
  [[ -n "$prev" ]] && silent
  msg="Agent at $(k "$ctx") / $figures: past soft the owner decides. Tell the owner your context, these figures and that each further call re-reads your whole context, and ask: go on here, or rotate. Their answer decides; no answer: finish the current issue, take no new one (unit-brief rule 12)."
  next=soft
fi
if (( ag )); then
  out="$(printf '{"injectSteps":[{"systemMessage":{"systemMessage":%s}}]}' "$(json_string "$msg")")"
else
  out="$(printf '{"hookSpecificOutput":{"hookEventName":"UserPromptSubmit","additionalContext":%s}}' "$(json_string "$msg")")"
fi
[[ -n "$next" ]] && { echo "$soft $hard $next" >"$st" 2>/dev/null || silent; }
printf '%s\n' "$out"
