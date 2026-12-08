#!/usr/bin/env bash
# Bare issue / PR numbers in messages to the owner (#151). Usage: bare-refs.sh stop|prompt.
#   stop    (Stop) counts the bare `#N`, `repo#N`, `owner/repo#N` of the final message
#           (last_assistant_message, else the assistant text after the last real user message of
#           transcript_path) into state/<sid>/bare-refs, one line "<count> <example>". It prints
#           nothing: it never blocks and gives no reason. Tool inputs (sent messages) are not read.
#           A ref already counted in the same turn (bare-refs-turn) is not counted again.
#   prompt  (UserPromptSubmit) one line of context from that file, then deletes it.
# Only in a registered coordinator. Antigravity (no final text in its Stop payload) records and
# reminds nothing: {"decision":"stop"} / {}. No network; every path exits 0 with a silent stderr.
set -u
exec 2>/dev/null
# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"
input="$(cat)"
mode="${1:-}"
ag_re='"conversationId"[[:space:]]*:'
if [[ "$input" =~ $ag_re ]]; then
  case "$mode" in stop) printf '{"decision":"stop"}\n' ;; prompt) printf '{}\n' ;; esac
  exit 0
fi

# Read into a variable, not a heredoc inside "$(...)" (macOS bash 3.2).
IFS= read -r -d '' SCAN_PY <<'PY' || true
import json, os, re, sys

def final_text(p):
    t = p.get("last_assistant_message")
    if isinstance(t, str) and t.strip():
        return t
    out = []
    with open(p["transcript_path"], encoding="utf-8", errors="replace") as fh:
        for line in fh:
            try:
                r = json.loads(line)
                if r.get("isSidechain") or r.get("isMeta") or r.get("isCompactSummary"):
                    continue
                c = r["message"]["content"]
                blocks = [{"type": "text", "text": c}] if isinstance(c, str) else [b for b in c if isinstance(b, dict)]
                texts = [b.get("text", "") for b in blocks if b.get("type") == "text"]
                if r.get("type") == "assistant":
                    out += texts
                elif r.get("type") == "user" and not any(b.get("type") == "tool_result" for b in blocks) \
                        and not "".join(texts).lstrip().startswith("Stop hook feedback"):
                    out = []
            except (ValueError, KeyError, TypeError, AttributeError):
                continue
    return "\n\n".join(out)

def drop_blocks(text):   # fenced and indented code blocks
    out, fence, blank, code, in_list = [], "", True, False, False
    for line in text.split("\n"):
        if fence:
            if re.match(r"[ \t>]*" + fence[0] + "{%d,}[ \t]*$" % len(fence), line):
                fence = ""
            out.append("")
            continue
        m = re.match(r"[ \t>]*(?:(?:[-*+]|\d{1,9}[.)])[ \t]+)?(`{3,}(?=[^`]*$)|~{3,})", line)
        if m:
            fence = m.group(1)
            out.append("")
            continue
        if not line.strip():
            blank = True
            out.append("")
            continue
        if (blank or code) and re.match(r" {8}|\t\t" if in_list else r" {4}|\t", line):
            code, blank = True, False
            out.append("")
            continue
        if re.match(r"[ \t]*(?:[-*+]|\d{1,9}[.)])[ \t]", line):
            in_list = True
        elif blank and not line[0].isspace():
            in_list = False
        code, blank = False, False
        out.append(line)
    return "\n".join(out)

LABEL = r"\[(?:[^\[\]\\]|\\.|\[(?:[^\[\]\\]|\\.)*\])*\]"
TITLE = r"""(?:"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'|\([^()]*\))"""
INLINE = LABEL + r"\(\s*(?:<[^<>\n]*>|(?:[^()\s]|\([^()\s]*\))*)(?:\s+" + TITLE + r")?\s*\)"
DEF = r"(?m)^ {0,3}\[((?:[^\[\]\\\n]|\\.)+)\]:[ \t]*(?:<[^<>\n]*>|\S+)(?:(?:[ \t]*\n)?[ \t]+" + TITLE + r")?[ \t]*$"
# One start per run of name characters (a start at every "-" or "." is quadratic).
REF = re.compile(r"(?:(?<![\w&#.-])((?:[A-Za-z0-9_-]+/)?[A-Za-z0-9_.-]*)|(?<![\w&#]))#([0-9]+)(?!\w|-[A-Za-z_])")
CSS = re.compile(r"(?<![\w-])(?:--[A-Za-z][\w-]*|(?:[a-z]+-)*color|background(?:-image)?|border(?:-[a-z]+)*"
                 r"|outline|box-shadow|text-shadow|fill|stroke)[ \t]*:")

def key(label):
    return " ".join(label.split()).lower()

def refs(text):
    text = drop_blocks(text.replace("\r\n", "\n"))
    text = re.sub(r"(?is)<(code|pre|a)\b[^<>]*>.*?</\1\s*>", " ", text)
    text = "\n\n".join(re.sub(r"(?s)(?<!`)(`+)(?!`).*?(?<!`)\1(?!`)", " ", p) for p in re.split(r"\n[ \t]*\n", text))
    defs = set(key(d) for d in re.findall(DEF, text))
    text = re.sub(DEF, " ", text)
    text = re.sub(INLINE, " ", text)
    if defs:
        def used(m):
            label = m.group(2) or m.group(1)[1:-1]
            return " " if key(label) in defs else m.group()
        text = re.sub("(" + LABEL + r")(?:\[([^\[\]]*)\])?", used, text)
    text = re.sub(r"<[A-Za-z][A-Za-z0-9+.-]+:[^<>\s]*>", " ", text)
    text = re.sub(r"(?<![A-Za-z0-9])(?:[A-Za-z][A-Za-z0-9+.-]*://|www\.|mailto:)\S+", " ", text)
    text = re.sub(r"(?<![\w@.-])(?:[A-Za-z0-9-]+\.)+[A-Za-z]{2,}/\S*", " ", text)   # no scheme
    text = re.sub(r"&#[xX]?[0-9A-Fa-f]+;", " ", text)
    found = []
    for line in text.split("\n"):
        css = CSS.search(line)
        for m in REF.finditer(line):
            name = (m.group(1) or "").lstrip(".-")
            if name.endswith((".", "-")):         # "fix-#5": the number alone
                name = ""
            if name in ("C", "F"):                # C#, F#
                continue
            if css and not name and len(m.group(2)) in (3, 6) and m.start(2) > css.end():
                continue                          # a hex colour
            found.append(name + "#" + m.group(2))
    return found

def lines(path):
    try:
        with open(path) as fh:
            return fh.read().split("\n")
    except (OSError, ValueError):
        return []

d = sys.argv[1]
found = refs(final_text(json.loads(sys.stdin.buffer.read().decode("utf-8", "replace"))))
turn, state = os.path.join(d, "bare-refs-turn"), os.path.join(d, "bare-refs")
seen = set(lines(turn))
new = [t for t in found if t not in seen]
if new:
    old = lines(state)
    m = re.match(r"([0-9]+) (\S+)$", old[0]) if old else None
    count, example = (int(m.group(1)), m.group(2)) if m else (0, new[0])
    with open(state + ".tmp", "w") as fh:
        fh.write("%d %s\n" % (count + len(new), example))
    os.replace(state + ".tmp", state)
    with open(turn, "a") as fh:
        fh.write("".join(t + "\n" for t in sorted(set(new))))
PY

record() {
  command -v python3 >/dev/null || return 0
  local sid d
  sid="$(hook_sid "$input")" || return 0
  registration_file "$sid" >/dev/null || return 0
  d="$(state_dir "$sid")" || return 0
  stop_continues "$input" || rm -f "$d/bare-refs-turn"
  printf '%s' "$input" | python3 -I -c "$SCAN_PY" "$d"
}

remind() {
  local sid f line msg re='^([1-9][0-9]*) ([A-Za-z0-9_./-]*#[0-9]+)$'
  sid="$(hook_sid "$input")" || return 0
  registration_file "$sid" >/dev/null || return 0
  f="$COORD_HOME/state/$sid/bare-refs"
  [[ -f "$f" ]] || return 0
  line="$(cat "$f")"
  rm -f "$f"
  [[ "$line" =~ $re ]] || return 0
  msg="Coordinator: ${BASH_REMATCH[1]} bare issue/PR number(s) in your last message to the owner (e.g. ${BASH_REMATCH[2]}): write each as a link with its title, [repo#N](url \"title\")."
  msg="$(json_string "$msg")" || return 0
  printf '{"hookSpecificOutput":{"hookEventName":"UserPromptSubmit","additionalContext":%s}}\n' "$msg"
}

case "$mode" in
  stop) (record) >/dev/null ;;
  prompt) (remind) ;;
esac
exit 0
