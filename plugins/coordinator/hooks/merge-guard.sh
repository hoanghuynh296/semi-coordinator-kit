#!/usr/bin/env bash
# PreToolUse guard (#152): a registered coordinator merges pull requests only with
# scripts/merge-pr.sh, which checks the head, CI and owner approval first. Denied:
#   - Bash / run_command: `gh pr merge` in any form (--auto too); `gh api` writes to
#     .../pulls/<n>/merge (-X/--method other than GET, or -f/-F/--field/--raw-field/--input given;
#     a plain GET is allowed) and calls naming mergePullRequest / enablePullRequestAutoMerge; the
#     same inside bash -c, sh -c, eval, $(...) and a shell reading its input (... | bash). Any
#     segment of a list counts. merge-pr.sh is allowed as its own invocation: its internal
#     `gh pr merge` is not seen here.
#   - mcp__ccd_pr__set_auto_merge unless enabled is false; any MCP tool that merges a pull request
#     (names ending in merge_pull_request; the hooks.json matchers list the exact names).
# Quoted text and heredoc bodies that are not executed are never denied (gh issue create --body,
# git commit -m, grep); the arguments of gh api are read even when quoted. Parsing: lib.sh,
# SHELL_PARSE_PY, shared with merge-reminder.sh.
# A bash prefilter runs first and needs no python3: no `gh ... pr ... merge` and no `gh` with
# /merge, mergePullRequest or enablePullRequestAutoMerge -> allow. A match without python3, or one
# the reader cannot parse, is denied.
# Affected: the registered coordinator session, its subagents included (they share its session
# id). Unregistered sessions and guard=off: allow.
# Known gaps: a graphql mutation read from a file, a command name from a variable or quoted apart
# (g''h), gh alias, a script file other than merge-pr.sh, curl to the API, git push to the base
# branch, COORDINATOR_GH or --owner-approved misuse, the web UI; with neither jq nor python3 the
# hook cannot read its input and allows.
set -u

# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"

input="$(cat)"
sid="$(hook_sid "$input")" || exit 0
ag=0; is_antigravity "$input" && ag=1
allow() {
  (( ag )) && printf '{"decision":"allow"}\n'
  exit 0
}
reg="$(registration_file "$sid")" || allow
[[ "$(reg_value "$reg" guard)" == "off" ]] && allow

plugin="$(cd "$(dirname "$0")/.." && pwd -P)"
deny() {
  local reason="Coordinator merge guard: $1. Merge only with bash \"$plugin/scripts/merge-pr.sh\" <owner/repo> <N> <head sha> (review-merge.md): it checks the head, CI and owner approval, merges and records the Next message."
  if (( ag )); then
    printf '{"decision":"deny","reason":%s}\n' "$(json_string "$reason")"
  else
    printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":%s}}\n' \
      "$(json_string "$reason")"
  fi
  exit 0
}

tool="$(json_get "$input" tool_name)"
[[ -z "$tool" ]] && tool="$(json_get "$input" toolCall.name)"

case "$tool" in
  *set_auto_merge)
    command -v python3 >/dev/null 2>&1 || deny "$tool cannot be checked without python3"
    printf '%s' "$input" | python3 -I -c '
import json, sys
d = json.load(sys.stdin)
a = d.get("tool_input") or (d.get("toolCall") or {}).get("args") or {}
sys.exit(0 if a.get("enabled") is False else 1)' 2>/dev/null && allow
    deny "$tool turns auto-merge on"
    ;;
  *merge_pull_request) deny "$tool merges a pull request" ;;
esac

cmd="$(json_get "$input" tool_input.command)"
[[ -z "$cmd" ]] && cmd="$(json_get "$input" toolCall.args.CommandLine)"
[[ -z "$cmd" ]] && allow

# Prefilter, no python3.
re_pr='gh.*pr.*merge'; re_api='gh.*(/merge|mergePullRequest|enablePullRequestAutoMerge)'
[[ "$cmd" =~ $re_pr || "$cmd" =~ $re_api ]] || allow
command -v python3 >/dev/null 2>&1 || deny "python3 is missing, so a command that may merge cannot be checked"

IFS= read -r -d '' guard <<'PY' || true
import sys
gql = re.compile(r"mergePullRequest|enablePullRequestAutoMerge")
endpoint = re.compile(r"(?:^|/)pulls/[^/\s]+/merge(?![\w-])")
pr_merge = re.compile(r"gh" + opts + "pr" + opts + r"merge(?:\s|$)")

def api_why(args):
    """Why the arguments of `gh api` merge a pull request, or None."""
    if any(gql.search(a) for a in args):
        return "gh api names mergePullRequest or enablePullRequestAutoMerge"
    if not any(endpoint.search(a) for a in args):
        return None
    for k, a in enumerate(args):
        flag, eq, val = a.partition("=")
        method = None
        if a in ("-X", "--method"):
            method = args[k + 1] if k + 1 < len(args) else ""
        elif a.startswith("-X"):
            method = a[2:]
        elif flag == "--method" and eq:
            method = val
        elif flag in ("-f", "-F", "--field", "--raw-field", "--input") or re.match(r"-[fF].", a):
            return "gh api writes to the pull request merge endpoint"
        if method is not None and method.upper() != "GET":
            return "gh api writes to the pull request merge endpoint"
    return None

def why(text, depth=0):
    if depth > 5:
        return "the command nests too deep to check"
    plain = commands(text)
    if plain is None:
        loose = loose_text(text)
        if may_merge.search(loose):
            return "gh pr merge in a command the guard cannot parse"
        if re.search(r"\bgh\b", loose) and (gql.search(text) or re.search(r"pulls/\S*/merge", text)):
            return "a gh merge call in a command the guard cannot parse"
        return None
    for c in plain:
        vals = [v for v, _ in c]
        for raw in (r for _, r in c):            # $(...) runs, quoted or not
            for m in re.finditer(sub, re.sub(sq, "''", raw)):
                w = why(m.group()[2:-1], depth + 1)
                if w:
                    return w
        for i, v in enumerate(vals):
            name = os.path.basename(v.replace("\\", ""))
            if name == "gh":
                rest = [re.sub(r"\s", "\x00", x) for x in vals[i:]]
                rest[0] = "gh"
                if pr_merge.match(" ".join(rest)):
                    return "gh pr merge"
                if vals[i + 1:i + 2] == ["api"]:
                    w = api_why(vals[i + 2:])
                    if w:
                        return w
            elif name in ("sh", "bash", "zsh", "dash", "ksh"):
                k, script = i + 1, None
                while k < len(vals):
                    a = vals[k]
                    if a in ("-o", "+o", "-O", "+O", "--rcfile", "--init-file"):
                        k += 2                   # an option with a value
                        continue
                    if re.match(r"-[a-zA-Z]*c[a-zA-Z]*$", a):
                        if vals[k + 1:k + 2] == ["--"]:
                            k += 1               # bash -c -- '<script>'
                        script = vals[k + 1] if k + 1 < len(vals) else ""
                        break
                    if a == "--" or not a.startswith(("-", "+")):
                        script = False if a != "--" or k + 1 < len(vals) else None
                        break                    # a script file
                    k += 1
                if script:
                    w = why(script, depth + 1)
                    if w:
                        return w
                elif script is None and (may_merge.search(text) or re.search(r"\bgh\b", text) and (
                        gql.search(text) or re.search(r"pulls/\S*/merge", text))):
                    return "a shell reads a merge from its input"
            elif name == "eval":
                w = why(" ".join(vals[i + 1:]), depth + 1)
                if w:
                    return w
    return None

try:
    w = why(sys.argv[1])
except Exception:
    w = "the guard could not read the command"
print(w or "")
PY
result="$(python3 -I -c "$SHELL_PARSE_PY$guard" "$cmd" 2>/dev/null)" || result="the guard could not read the command"
[[ -n "$result" ]] && deny "$result"
allow
