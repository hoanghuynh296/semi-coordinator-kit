#!/usr/bin/env bash
# SubagentStop hook (Claude Code; #149): records a Reviewer's passing verdict, the only record
# merge-pr.sh accepts. Only in a registered coordinator session (the payload's session_id is the
# coordinator's own) and only when the payload's agent_type is coordinator:reviewer.
# The Reviewer's text: last_assistant_message when present, else the message of the last
# SubagentHandback tool call in agent_transcript_path (what Claude Code desktop sends; the payload
# has no last_assistant_message), else the last assistant text there. Only assistant entries
# count, never user entries or tool results. No such entry: one retry after a second, then skip.
# Code fences, bold and backticks around its lines are ignored. Its first line must be
# "Verdict: APPROVE", with exactly one "PR: <owner/repo>#<n>" and one "Head: <40-hex sha>" line;
# then the text goes, through a temp file and a rename, to
#   $COORD_HOME/verdicts/<owner>__<repo>__<n>__<head>      (owner, repo and head in lower case)
# A Reviewer output that writes nothing leaves one line "<time> <owner/repo#n|?> <head|?> <why>"
# in $COORD_HOME/verdicts/.last-skip; merge-pr.sh prints it when PR and head match. Another agent
# writes nothing. No output on Claude Code. Antigravity has no SubagentStop: {} (parity) and no
# record, so merge-pr.sh refuses there and the owner merges in the GitHub UI.
set -u

# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"

input="$(cat)"
if is_antigravity "$input"; then printf '{}\n'; exit 0; fi
[[ "$(json_get "$input" agent_type)" == "coordinator:reviewer" ]] || exit 0
sid="$(hook_sid "$input")" || exit 0
registration_file "$sid" >/dev/null || exit 0
dir="$COORD_HOME/verdicts"
mkdir -p "$dir" 2>/dev/null || exit 0
# Read into a variable, not a heredoc inside "$(...)": macOS bash 3.2 scans such a body for quotes.
IFS= read -r -d '' VERDICT_READ_PY <<'PY' || true
import json, re, sys, time
d = json.loads(sys.stdin.read())
def from_transcript(path):
    hand, last = None, None
    for raw in open(path, encoding="utf-8"):
        try:
            e = json.loads(raw)
        except ValueError:
            continue
        m = e.get("message") if isinstance(e, dict) else None
        if e.get("type") != "assistant" or not isinstance(m, dict) or not isinstance(m.get("content"), list):
            continue
        for c in m["content"]:
            if not isinstance(c, dict):
                continue
            if c.get("type") == "tool_use" and c.get("name") == "SubagentHandback":
                msg = (c.get("input") or {}).get("message")
                if isinstance(msg, str) and msg.strip():
                    hand = msg
            elif c.get("type") == "text" and (c.get("text") or "").strip():
                last = c["text"]
    return hand if hand is not None else last
text = d.get("last_assistant_message") or ""
path = d.get("agent_transcript_path") or ""
if not text.strip() and path:
    for attempt in (0, 1):
        try:
            text = from_transcript(path) or ""
        except OSError:
            text = ""
        if text.strip() or attempt:
            break
        time.sleep(1)
lines = []
for l in text.split("\n"):
    s = l.strip()
    if s.startswith("```") or s.startswith("~~~"):
        continue
    s = s.replace("**", "").replace("`", "").strip()
    if s:
        lines.append(s)
pr = [m for m in (re.fullmatch(r"PR: ([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)#([0-9]+)", l) for l in lines) if m]
hd = [m for m in (re.fullmatch(r"Head: ([0-9a-fA-F]{40})", l) for l in lines) if m]
pr_s = "%s/%s#%s" % pr[0].groups() if len(pr) == 1 else "?"
hd_s = hd[0].group(1).lower() if len(hd) == 1 else "?"
def skip(why):
    print("skip %s %s %s" % (pr_s, hd_s, why)); sys.exit()
if not lines:
    skip("no Reviewer output in the payload or in an assistant entry of its transcript")
if lines[0] != "Verdict: APPROVE":
    skip("first line is %r, not Verdict: APPROVE" % lines[0][:60])
if pr_s == "?" or hd_s == "?":
    skip("APPROVE without exactly one PR: <owner/repo>#<n> line and one full 40-hex Head: line")
o, r, n = pr[0].groups()
print("%s__%s__%s__%s" % (o.lower(), r.lower(), n, hd_s))
print("\n".join(lines))
PY
res="$(printf '%s' "$input" | python3 -I -c "$VERDICT_READ_PY" 2>/dev/null)" || res="skip ? ? the hook could not read its input"
first="${res%%$'\n'*}"
case "$first" in
  "") exit 0 ;;
  skip\ *) printf '%s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${first#skip }" >"$dir/.last-skip" 2>/dev/null; exit 0 ;;
esac
tmp="$(mktemp "$dir/.tmp.XXXXXX" 2>/dev/null)" || exit 0
if printf '%s\n' "${res#*$'\n'}" >"$tmp" && mv -f "$tmp" "$dir/$first"; then exit 0; fi
rm -f "$tmp"
exit 0
