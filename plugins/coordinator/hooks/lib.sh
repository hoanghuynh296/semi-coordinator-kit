#!/usr/bin/env bash
# Shared helpers for the coordinator hooks. Uses jq when present, else python3.
# Registration files live in ${COORDINATOR_HOME:-$HOME/.claude/coordinator}/sessions/<session_id>
# and hold key=value lines: ledger=<abs dir>, project=<abs dir>, registered=<date>.

COORD_HOME="${COORDINATOR_HOME:-$HOME/.claude/coordinator}"

# have_jq: jq available and not disabled (COORDINATOR_NO_JQ=1 forces the python3 path, for tests)
have_jq() { [[ -z "${COORDINATOR_NO_JQ:-}" ]] && command -v jq >/dev/null 2>&1; }

# json_get <json> <field>  -> prints a top-level or dotted field ("" when missing)
json_get() {
  local json="$1" field="$2"
  if have_jq; then
    printf '%s' "$json" | jq -r --arg f "$field" 'getpath($f | split(".") | map(tonumber? // .)) // "" | tostring' 2>/dev/null
  elif command -v python3 >/dev/null 2>&1; then
    printf '%s' "$json" | python3 -I -c '
import json, sys
f = sys.argv[1].split(".")
try:
    v = json.load(sys.stdin)
    for k in f:
        if isinstance(v, dict):
            v = v.get(k)
        elif isinstance(v, list) and k.isdigit() and int(k) < len(v):
            v = v[int(k)]
        else:
            v = None
    if v is None:
        print("")
    elif isinstance(v, (bool, dict, list)):
        print(json.dumps(v))
    else:
        print(v)
except Exception:
    print("")
' "$field"
  else
    echo "coordinator hook: needs jq or python3" >&2
    return 1
  fi
}

# json_string <text> -> JSON string literal
json_string() {
  if have_jq; then
    printf '%s' "$1" | jq -Rs .
  else
    printf '%s' "$1" | python3 -I -c 'import json,sys; print(json.dumps(sys.stdin.read()))'
  fi
}

# is_antigravity <json> -> 0 when the hook input is an Antigravity payload (has conversationId)
is_antigravity() {
  [[ -n "$(json_get "$1" conversationId)" ]]
}

# hook_sid <json> -> session_id (Claude Code) or conversationId (Antigravity)
hook_sid() {
  local s
  s="$(json_get "$1" session_id)"
  [[ -n "$s" ]] || s="$(json_get "$1" conversationId)"
  [[ -n "$s" ]] || return 1
  printf '%s' "$s"
}

# registration_file <session_id> -> path if the session is a registered coordinator
registration_file() {
  local sid="$1"
  [[ "$sid" =~ ^[A-Za-z0-9_-]+$ ]] || return 1
  local f="$COORD_HOME/sessions/$sid"
  [[ -f "$f" ]] || return 1
  printf '%s' "$f"
}

# reg_value <file> <key>
reg_value() {
  sed -n "s/^$2=//p" "$1" | head -n 1
}

# reg_values <file> <key> -> every value of a repeated key, one per line
reg_values() {
  sed -n "s/^$2=//p" "$1"
}

# Per-session hook state of a registered coordinator: $COORD_HOME/state/<session_id>/
#   pending-next   one line per merged PR still waiting for "PR #N merged. Next: ..":
#                  "<owner/repo>#<N> <UTC time>" (the key is the first field)
#   stop-blocks    how many times next-guard.sh has blocked in the current turn
#   rotation-blocks  the same for rotation-guard.sh
#   bare-refs      "<count> <example>" of bare issue/PR numbers, until the next prompt; bare-refs-turn
#                  the refs counted in this turn (both bare-refs.sh)
#   agent-context  "<soft> <hard> [soft|mid]" of an agent session: its brief's figures and the
#                  last context warning given (agent-context.sh)
state_dir() {
  local sid="$1"
  [[ "$sid" =~ ^[A-Za-z0-9_-]+$ ]] || return 1
  local d="$COORD_HOME/state/$sid"
  mkdir -p "$d" && printf '%s' "$d"
}

# stop_continues <json> -> 0 when this stop follows one that a Stop hook blocked in the same turn:
# stop_hook_active (Claude Code) or continuationActive (Antigravity) is true. Only when the input
# has neither field, Antigravity's executionNum above 0 says the same.
stop_continues() {
  local v re='"(stop_hook_active|continuationActive)"[[:space:]]*:'
  if [[ "$1" =~ $re ]]; then
    v="$(json_get "$1" stop_hook_active)"
    [[ -z "$v" ]] && v="$(json_get "$1" continuationActive)"
    [[ "$v" == true ]]
  else
    v="$(json_get "$1" executionNum)"
    [[ "$v" =~ ^[1-9][0-9]*$ ]]
  fi
}

# turn_blocks <json> <counter file> -> how often this guard has blocked in the current turn. The
# first stop of a turn clears the counter. A guard that allows a stop at its cap keeps it:
# another Stop hook can block that same stop, and the count must outlive that (#84).
turn_blocks() {
  local c=0
  if stop_continues "$1"; then
    [[ -f "$2" ]] && c="$(cat "$2" 2>/dev/null)"
    [[ "$c" =~ ^[0-9]+$ ]] || c=0
  else
    rm -f "$2"
  fi
  printf '%s' "$c"
}

# valid_key <owner/repo#N>
valid_key() { [[ "$1" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+#[0-9]+$ ]]; }

# give_up <guard> <session> <key>: a Stop guard that lets a stop through at its block cap appends
# "<UTC time> <guard> <session> <key>" to $COORD_HOME/give-ups.log (#153), outside the per-session
# state, so it survives unregister and rotation; scripts/give-ups.sh counts them. Spaces and
# newlines in the fields become "_". Never fails and prints nothing: a log error changes no output.
give_up() {
  local g s k
  g="$(printf '%s' "$1" | tr -s ' \t\r\n' '_')"; s="$(printf '%s' "$2" | tr -s ' \t\r\n' '_')"
  k="$(printf '%s' "$3" | tr -s ' \t\r\n' '_')"
  { mkdir -p "$COORD_HOME" && printf '%s %s %s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${g:--}" "${s:--}" "${k:--}" >>"$COORD_HOME/give-ups.log"; } 2>/dev/null || true
}

# pending_add <sid> <owner/repo#N>: record (or refresh) a merged PR waiting for its Next message
pending_add() {
  valid_key "$2" || return 1
  local d f; d="$(state_dir "$1")" || return 1; f="$d/pending-next"
  pending_remove "$1" "$2" || true
  printf '%s %s\n' "$2" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >>"$f"
  rm -f "$d/stop-blocks"
}

# pending_remove <sid> <owner/repo#N>: returns 0 when that PR was pending. GitHub names are
# case-insensitive, so O/R#7 and o/r#7 are the same PR.
pending_remove() {
  local d f; d="$(state_dir "$1")" || return 1; f="$d/pending-next"
  [[ -f "$f" ]] || return 1
  awk -v k="$2" 'tolower($1) == tolower(k) {found=1} END {exit !found}' "$f" || return 1
  awk -v k="$2" 'tolower($1) != tolower(k)' "$f" >"$f.tmp" || true
  mv "$f.tmp" "$f"
  [[ -s "$f" ]] || rm -f "$f" "$d/stop-blocks"
  return 0
}

# pending_keys <sid> [N]: the pending keys, one per line (only those for PR number N if given)
pending_keys() {
  local d; d="$(state_dir "$1")" || return 0
  [[ -f "$d/pending-next" ]] || return 0
  if [[ -n "${2:-}" ]]; then awk -v n="#$2" '{ if (substr($1, length($1) - length(n) + 1) == n) print $1 }' "$d/pending-next"
  else awk '{print $1}' "$d/pending-next"; fi
}

# pending_resolve <sid> <ref>: <ref> is owner/repo#N, #N or N. Prints the one pending key it
# names; returns 1 when none, 2 when a bare number matches PRs in several repos.
pending_resolve() {
  local ref="${2#PR }"; ref="${ref# }"
  if valid_key "$ref"; then
    local hit; hit="$(pending_keys "$1" | grep -ixF -- "$ref" | head -n 1)"
    [[ -n "$hit" ]] && { printf '%s' "$hit"; return 0; }
    return 1
  fi
  ref="${ref#\#}"
  [[ "$ref" =~ ^[0-9]+$ ]] || return 1
  local keys n
  keys="$(pending_keys "$1" "$ref")"
  n="$(printf '%s' "$keys" | grep -c . || true)"
  [[ "$n" -eq 0 ]] && return 1
  [[ "$n" -gt 1 ]] && return 2
  printf '%s' "$keys"
}

# next_exempt <head branch> <author login>: 0 when a merged PR needs no Next message - heads
# release/*, backmerge/*, coordinator/* (the coordinator's own branches), or a PR by
# $COORDINATOR_GH_LOGIN. The same rule as merge-reminder.sh; used by scripts/merge-pr.sh.
next_exempt() {
  case "$1" in release/*|backmerge/*|coordinator/*) return 0 ;; esac
  [[ -n "${COORDINATOR_GH_LOGIN:-}" && -n "$2" && "$2" == "$COORDINATOR_GH_LOGIN" ]]
}

# SHELL_PARSE_PY: the Python shell reader shared by merge-reminder.sh and merge-guard.sh (#152).
# A hook runs it as python3 -I -c "$SHELL_PARSE_PY$own_code". It defines:
#   commands(text)  the simple commands of a plain list (words, quotes, $X, $(...), redirections,
#                   joined by ; | && || newline), each as [(value, as written)]; None otherwise
#   expands(raw)    the word as written has $, ` or \ outside single quotes
#   loose_text(cmd) for a command commands() cannot read: the text without heredoc bodies, quoted
#                   strings and comments, unless a shell, $(...) or backticks could run them
#   may_merge, shells, sub, sq, dq, opts  the regexes behind them
# Read into a variable, not a heredoc inside "$(...)": macOS bash 3.2 scans such a body for quotes.
IFS= read -r -d '' SHELL_PARSE_PY <<'PY' || true
import os, re
sq, var = r"'[^']*'", r"\$(?:\w+|\{\w+\}|[?#])"
sub = r"""\$\((?:'[^']*'|"[^"$`\\]*"|[^()'"`\\\#<])*\)"""        # $(...), nothing nested but plain quotes
dq = r'"(?:[^"$`\\]|\\[\s\S]|' + var + "|" + sub + ')*"'
atom = "|".join([sq, dq, sub, var, r"\\[^\n]", r"[\w./:@%+,=~-]"])
token = re.compile(r"(?P<sp>[ \t]+|\\\n|#[^\n]*)|(?P<redir>[0-9]*(?:>>?|<)(?:&(?P<fd>[0-9]+))?|&>>?)|(?P<sep>&&|\|\||[;|\n])"
                   r"|(?P<word>(?:" + atom + r")(?:" + atom + r"|#|\\\n)*)")
opts = r"(?:\s+-\S+(?:\s+[^\s-]\S*)?)*\s+"
may_merge = re.compile(r"\bgh" + opts + "pr" + opts + r"merge\b")
shells = re.compile(r"(?<![\w.-])(sh|bash|zsh|dash|ksh|eval|xargs|ssh|source|trap|alias)(?![\w.-])")

def commands(text):
    out, words, i, target = [], [], 0, False
    while i < len(text):
        m = token.match(text, i)
        if not m:
            return None
        i = m.end()
        if m.group("word"):
            if not target:              # a redirection's target is no argument
                raw = re.sub("(" + dq + "|" + sq + r")|\\\n", lambda q: q.group(1) or "", m.group())
                words.append((re.sub(r"""'([^']*)'|"([^"]*)\"""", lambda q: q.group(1) or q.group(2) or "", raw), raw))
            target = False
        elif not m.group("sp"):
            if target:                  # a redirection without a target: <<, >|, <(
                return None
            if m.group("redir"):
                target = not m.group("fd")
            else:
                out.append(words); words = []
    return None if target else [c for c in out + [words] if c]

def expands(raw):
    return bool(re.search(r"[$`\\]", re.sub("(" + dq + ")|" + sq, lambda q: q.group(1) or "", raw)))

def loose_text(cmd):
    text = re.sub(r"<<-?[ \t]*(['\"]?)(\w+)\1([^\n]*)\n(.*?\n)??[ \t]*\2(?=\s|\)|$)",
                  lambda h: h.group(0) if not h.group(1) and re.search(r"\$\(|`", h.group(4) or "") else h.group(3),
                  cmd, flags=re.S)
    if shells.search(text):
        text = cmd
    elif not re.search(r"\$\(|`", text):
        text = re.sub(r"""\\.|"(?:\\.|[^"\\])*"|'[^']*'|(?<![^\s;&|(])\#[^\n]*""", " ", text, flags=re.S)
    return text.replace("\\\n", " ")     # line continuations, after the comments went
PY

# Kit version (#54). No network; every helper prints nothing on any error (fail open).
# kit_root: the plugin root this hook runs from (Claude Code: $CLAUDE_PLUGIN_ROOT, the cache
# folder of the version the session loaded; else the folder above hooks/).
kit_root() {
  if [[ -n "${CLAUDE_PLUGIN_ROOT:-}" && -d "${CLAUDE_PLUGIN_ROOT}" ]]; then printf '%s' "$CLAUDE_PLUGIN_ROOT"
  else (cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd); fi
}

# kit_version <plugin root> [ag]: the version in the manifest of that kit
# (.claude-plugin/plugin.json for Claude Code, plugin.json for Antigravity).
kit_version() {
  local m="$1/.claude-plugin/plugin.json"
  [[ -n "${2:-}" ]] && m="$1/plugin.json"
  [[ -f "$m" ]] || return 0
  sed -n 's/^ *"version": *"\([0-9][0-9.]*\)".*/\1/p' "$m" 2>/dev/null | head -n 1
}

# kit_installed_version [ag]: the newest coordinator version installed for this runtime.
# Claude Code: the coordinator@* entries of installed_plugins.json ($COORDINATOR_CC_INSTALLED,
# default ${CLAUDE_CONFIG_DIR:-~/.claude}/plugins/installed_plugins.json). Antigravity: the
# manifest behind the plugin link ($COORDINATOR_AG_LINK, default ~/.gemini/config/plugins/coordinator).
kit_installed_version() {
  if [[ -n "${1:-}" ]]; then
    kit_version "${COORDINATOR_AG_LINK:-$HOME/.gemini/config/plugins/coordinator}" ag
    return 0
  fi
  local f="${COORDINATOR_CC_INSTALLED:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/installed_plugins.json}"
  [[ -f "$f" ]] || return 0
  command -v python3 >/dev/null 2>&1 || return 0
  python3 -I -c '
import json, sys
try:
    d = json.load(open(sys.argv[1]))
    p = d.get("plugins", d) if isinstance(d, dict) else {}
    vs = []
    for k, rows in p.items():
        if k.split("@")[0] != "coordinator":
            continue
        for r in rows if isinstance(rows, list) else [rows]:
            v = str((r or {}).get("version", ""))
            if v and all(x.isdigit() for x in v.split(".")):
                vs.append(tuple(int(x) for x in v.split(".")))
    if vs:
        print(".".join(str(x) for x in max(vs)))
except Exception:
    pass
' "$f" 2>/dev/null || true
}

# version_gt <a> <b>: 0 when version a is newer than b, part by part as numbers, a missing part
# counting as 0 (0.10.0 > 0.9.0, 1.0.0.1 > 1.0.0, 1.0.0.0 == 1.0.0)
version_gt() {
  [[ "$1" =~ ^[0-9]+(\.[0-9]+)*$ && "$2" =~ ^[0-9]+(\.[0-9]+)*$ ]] || return 1
  awk -v a="$1" -v b="$2" 'BEGIN { na = split(a, x, "."); nb = split(b, y, "."); n = na > nb ? na : nb
    for (i = 1; i <= n; i++) { p = x[i] + 0; q = y[i] + 0; if (p > q) exit 0; if (p < q) exit 1 }
    exit 1 }'
}

# The version a session runs is kept in $COORD_HOME/state/<sid>/kit-running, written by the
# SessionStart hook for every session it speaks to (silent sessions get none, so kit-notice.sh
# stays silent for them). Claude Code: the version of kit_root, rewritten at every start (a
# resume after /reload-plugins runs the new cache). Antigravity: the version seen at the
# conversation's first start, kept, because ag-install.sh checks the new tag out in place and
# the hook's own manifest then already says the new version.
kit_running() { # <sid> [ag]
  [[ "$1" =~ ^[A-Za-z0-9_-]+$ ]] || return 0
  local f="$COORD_HOME/state/$1/kit-running" v
  if [[ -n "${2:-}" && -s "$f" ]]; then head -n 1 "$f"; return 0; fi
  v="$(kit_version "$(kit_root)" "${2:-}")"
  [[ -n "$v" ]] || return 0
  mkdir -p "$COORD_HOME/state/$1" 2>/dev/null && printf '%s\n' "$v" >"$f" 2>/dev/null
  printf '%s' "$v"
}

kit_rotate_text() { # <running> <installed>
  printf 'Coordinator kit %s runs here; %s is installed: rotate this session at the next safe point (a coordinator: handover.md, then a replacement; an agent: once its PR is merged, tell its coordinator).' "$1" "$2"
}

# kit_line <sid> [ag]: the SessionStart kit line ("" when the version is unknown). A rotate line
# is remembered (kit-notified), so kit-notice.sh does not repeat it.
kit_line() {
  local run new
  run="$(kit_running "$1" "${2:-}")"
  [[ -n "$run" ]] || return 0
  new="$(kit_installed_version "${2:-}")"
  if version_gt "$new" "$run"; then
    printf '%s\n' "$new" >"$COORD_HOME/state/$1/kit-notified" 2>/dev/null
    kit_rotate_text "$run" "$new"
  else
    printf 'Coordinator kit %s.' "$run"
  fi
}

# kit_notice <sid> [ag]: for kit-notice.sh on each prompt - the rotate line once per newer
# installed version, only in a session SessionStart recorded; "" otherwise. Claude Code
# compares the hook's own root (the session's loaded version), Antigravity the recorded one.
kit_notice() {
  [[ "$1" =~ ^[A-Za-z0-9_-]+$ ]] || return 0
  local d="$COORD_HOME/state/$1" run new
  [[ -s "$d/kit-running" ]] || return 0
  if [[ -n "${2:-}" ]]; then run="$(head -n 1 "$d/kit-running")"; else run="$(kit_version "$(kit_root)")"; fi
  new="$(kit_installed_version "${2:-}")"
  version_gt "$new" "$run" || return 0
  [[ "$(head -n 1 "$d/kit-notified" 2>/dev/null)" == "$new" ]] && return 0
  printf '%s\n' "$new" >"$d/kit-notified" 2>/dev/null || return 0
  kit_rotate_text "$run" "$new"
}
