#!/usr/bin/env bash
# SubagentStop hook (Claude Code; #149): records a Reviewer's passing verdict, the only record
# merge-pr.sh accepts. It writes only when the payload's agent_type is coordinator:reviewer and
# its last_assistant_message starts with the line "Verdict: APPROVE" and holds exactly one
# "PR: <owner/repo>#<n>" line and one "Head: <40-hex sha>" line. Then the message goes, through
# a temp file and a rename, to
#   $COORD_HOME/verdicts/<owner>__<repo>__<n>__<head>      (owner, repo and head in lower case)
# Anything else (another agent, a spec verdict, CHANGES REQUIRED, a short or second head) writes
# nothing. No output on Claude Code. Antigravity has no SubagentStop: it gets {} (parity) and no
# record, so merge-pr.sh refuses there and the owner merges in the GitHub UI.
set -u

# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"

input="$(cat)"
if is_antigravity "$input"; then printf '{}\n'; exit 0; fi
[[ "$(json_get "$input" agent_type)" == "coordinator:reviewer" ]] || exit 0
msg="$(json_get "$input" last_assistant_message)"
[[ -n "$msg" ]] || exit 0
name="$(printf '%s' "$msg" | python3 -I -c '
import re, sys
lines = [l.rstrip() for l in sys.stdin.read().split("\n")]
if not lines or lines[0] != "Verdict: APPROVE":
    sys.exit(1)
pr = [m for m in (re.fullmatch(r"PR: ([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)#([0-9]+)", l) for l in lines) if m]
hd = [m for m in (re.fullmatch(r"Head: ([0-9a-fA-F]{40})", l) for l in lines) if m]
if len(pr) != 1 or len(hd) != 1:
    sys.exit(1)
o, r, n = pr[0].groups()
print(f"{o.lower()}__{r.lower()}__{n}__{hd[0].group(1).lower()}")
' 2>/dev/null)" || exit 0
[[ -n "$name" ]] || exit 0
dir="$COORD_HOME/verdicts"
mkdir -p "$dir" 2>/dev/null || exit 0
tmp="$(mktemp "$dir/.tmp.XXXXXX" 2>/dev/null)" || exit 0
if printf '%s\n' "$msg" >"$tmp" && mv -f "$tmp" "$dir/$name"; then exit 0; fi
rm -f "$tmp"
exit 0
