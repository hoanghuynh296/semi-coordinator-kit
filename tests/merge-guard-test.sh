#!/usr/bin/env bash
# merge-guard.sh (#152): a registered coordinator merges only with merge-pr.sh. Temporary
# COORDINATOR_HOME; the real one is untouched.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
plugin="$root/plugins/coordinator"; hook="$plugin/hooks/merge-guard.sh"
w="$root/tests/.work/merge-guard"; rm -rf "${w:?}"; mkdir -p "$w/ledger" "$w/unit" "$w/bin"
export COORDINATOR_HOME="$w/home"
touch "$w/ledger/COORDINATION.md"
bash "$plugin/scripts/register.sh" coord "$w/ledger" "$w/unit" >/dev/null
bash "$plugin/scripts/register.sh" coord-off "$w/ledger" "$w/unit" --no-guard >/dev/null

pass=0; failn=0
# run <name> <allow|deny> <json>
run() {
  local out got=allow; out="$(printf '%s' "$3" | bash "$hook" 2>/dev/null)"
  [[ "$out" == *'"permissionDecision":"deny"'* || "$out" == *'"decision":"deny"'* ]] && got=deny
  if [[ "$got" == "$2" ]]; then pass=$((pass+1)); printf 'PASS %-5s %s\n' "$got" "$1"
  else failn=$((failn+1)); printf 'FAIL got %s want %s: %s\n%s\n' "$got" "$2" "$1" "$out"; fi
}
bashj() { # <session> <command> [extra top-level JSON fields]
  local extra='{}'; [[ $# -ge 3 ]] && extra="$3"
  python3 -I -c 'import json,sys; d={"session_id":sys.argv[1],"cwd":"/tmp","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":sys.argv[2]}}; d.update(json.loads(sys.argv[3])); print(json.dumps(d))' "$1" "$2" "$extra"; }
c() { run "$1" "$2" "$(bashj coord "$3")"; }
mcp() { # <session> <tool> <input JSON>
  printf '{"session_id":"%s","hook_event_name":"PreToolUse","tool_name":"%s","tool_input":%s}' "$1" "$2" "$3"; }

for mode in jq python3; do
  echo "--- JSON via $mode"
  [[ $mode == python3 ]] && export COORDINATOR_NO_JQ=1
  echo "-- 1 segments: any denied segment denies; merge-pr.sh alone is allowed"
  c "merge-pr.sh; gh pr merge 6"            deny  "bash $plugin/scripts/merge-pr.sh o/r 6 abc1234; gh pr merge 6"
  c "plain merge-pr.sh"                     allow "bash $plugin/scripts/merge-pr.sh o/r 6 abc1234 --method squash"
  c "merge-pr.sh direct"                    allow "$plugin/scripts/merge-pr.sh o/r 6 abc1234"
  c "gh pr merge 6"                         deny  "gh pr merge 6"
  c "gh pr merge --auto"                    deny  "gh pr merge 6 --auto --squash"
  c "after &&"                              deny  "git pull && gh pr merge 6 -R o/r"
  c "full path, env prefix"                 deny  "GH_REPO=o/r /opt/homebrew/bin/gh pr merge 6"
  c "gh -R x pr merge"                      deny  "gh -R o/r pr merge 6"
  c "if/then"                               deny  "if true; then gh pr merge 6; fi"
  c "xargs"                                 deny  "echo 6 | xargs gh pr merge"
  echo "-- 3 quoted mentions and heredoc bodies are not run"
  c "gh issue create --body"                allow 'gh issue create --title x --body "never gh pr merge 6 by hand"'
  c "git commit -m"                         allow "git commit -m 'docs: gh pr merge is denied'"
  c "grep"                                  allow "grep -rn 'gh pr merge' plugins/"
  c "heredoc body"                          allow "$(printf 'gh issue create --body "$(cat <<%sEOF%s\nuse gh pr merge 6\nEOF\n)"' "'" "'")"
  c "gh pr view"                            allow "gh pr view 6 --json mergeable,mergeStateStatus"
  c "gh pr list --search merge"             allow "gh pr list --search merge"
  echo "-- 4 unparseable merges are denied"
  c "subshell"                              deny  "( gh pr merge 6 )"
  c "backticks"                             deny  'echo `gh pr merge 6`'
  c "\$(...) merge"                         deny  'x="$(gh pr merge 6)"'
  c "process substitution"                  deny  "gh pr merge 6 < <(echo y)"
  echo "-- shells"
  c "bash -c"                               deny  'bash -c "gh pr merge 6"'
  c "sh -lc"                                deny  "sh -lc 'gh pr merge 6 --squash'"
  c "eval"                                  deny  "eval gh pr merge 6"
  c "eval quoted"                           deny  "eval 'gh api -X PUT repos/o/r/pulls/6/merge'"
  c "bash script file"                      allow "bash scripts/check.sh pr merge"
  c "bash -o pipefail -c"                   deny  'bash -o pipefail -c "gh pr merge 6"'
  c "bash +O extglob -c"                    deny  "bash +O extglob -c 'gh pr merge 6'"
  c "bash -c -- script"                     deny  'bash -c -- "gh pr merge 6"'
  c "echo | bash"                           deny  'echo "gh pr merge 6" | bash'
  c "printf | sh -s"                        deny  "printf 'gh api -X PUT repos/o/r/pulls/6/merge' | sh -s"
  c "bash < file, no merge text"            allow "bash < steps.sh"
  echo "-- gh api"
  c "GET merge endpoint"                    allow "gh api repos/o/r/pulls/6/merge"
  c "explicit GET"                          allow "gh api -X GET repos/o/r/pulls/6/merge"
  c "PUT"                                   deny  "gh api -X PUT repos/o/r/pulls/6/merge"
  c "--method=POST quoted"                  deny  'gh api --method=POST "/repos/o/r/pulls/6/merge"'
  c "-f field"                              deny  "gh api repos/o/r/pulls/6/merge -f merge_method=squash"
  c "--input"                               deny  "gh api repos/o/r/pulls/6/merge --input body.json"
  c "graphql mergePullRequest"              deny  "gh api graphql -f query='mutation { mergePullRequest(input: {pullRequestId: \"x\"}) { clientMutationId } }'"
  c "graphql auto-merge"                    deny  "gh api graphql -f query='mutation { enablePullRequestAutoMerge(input: {}) { clientMutationId } }'"
  c "other gh api"                          allow "gh api repos/o/r/pulls/6/reviews -f event=APPROVE"
  c "ordinary command"                      allow "ls -la"
  echo "-- 2 who is affected"
  run "unregistered session"                allow "$(bashj other 'gh pr merge 6')"
  run "guard=off"                           allow "$(bashj coord-off 'gh pr merge 6')"
  run "subagent of the coordinator"         deny  "$(bashj coord 'gh pr merge 6' '{"agent_id":"a1","agent_type":"coordinator:oneoff-builder"}')"
  echo "-- MCP tools"
  run "set_auto_merge on"                   deny  "$(mcp coord mcp__ccd_pr__set_auto_merge '{"enabled":true}')"
  run "set_auto_merge off"                  allow "$(mcp coord mcp__ccd_pr__set_auto_merge '{"enabled":false}')"
  run "set_auto_merge, no enabled"          deny  "$(mcp coord mcp__ccd_pr__set_auto_merge '{}')"
  run "github merge_pull_request"           deny  "$(mcp coord mcp__github__merge_pull_request '{"owner":"o","repo":"r","pullNumber":6}')"
  run "MCP merge, unregistered"             allow "$(mcp other mcp__github__merge_pull_request '{"pullNumber":6}')"
done
unset COORDINATOR_NO_JQ

echo "--- without python3: the prefilter alone"
for t in bash cat dirname sed head jq tr; do p="$(command -v "$t")" && ln -sf "$p" "$w/bin/$t"; done
nopy() { printf '%s' "$(bashj coord "$1")" >"$w/in.json"; PATH="$w/bin" "$w/bin/bash" "$hook" <"$w/in.json" 2>/dev/null; }
out="$(nopy 'ls')"; [[ -z "$out" ]] && { pass=$((pass+1)); echo "PASS no python3: ls allowed"; } || { failn=$((failn+1)); echo "FAIL no python3: ls -> $out"; }
out="$(nopy 'gh pr merge 6')"; [[ "$out" == *'"permissionDecision":"deny"'* ]] && { pass=$((pass+1)); echo "PASS no python3: gh pr merge 6 denied"; } || { failn=$((failn+1)); echo "FAIL no python3: gh pr merge 6 -> $out"; }

echo "--- the message names merge-pr.sh"
out="$(bashj coord 'gh pr merge 6' | bash "$hook")"
[[ "$out" == *"scripts/merge-pr.sh"* ]] && { pass=$((pass+1)); echo "PASS deny reason names merge-pr.sh"; } || { failn=$((failn+1)); echo "FAIL reason: $out"; }

echo "--- Antigravity"
agj() { printf '{"conversationId":"%s","hookEventName":"PreToolUse","toolCall":{"id":"t","name":"run_command","args":{"CommandLine":"%s"}}}' "$1" "$2"; }
out="$(agj coord 'gh pr merge 6 --squash' | bash "$hook")"
[[ "$out" == '{"decision":"deny","reason":'*merge-pr.sh* ]] && { pass=$((pass+1)); echo "PASS AG: deny with reason"; } || { failn=$((failn+1)); echo "FAIL AG deny: $out"; }
out="$(agj coord 'git status' | bash "$hook")"
[[ "$out" == '{"decision":"allow"}' ]] && { pass=$((pass+1)); echo "PASS AG: allow"; } || { failn=$((failn+1)); echo "FAIL AG allow: $out"; }

echo "--- the two hooks.json files guard the same MCP tools"
python3 -I - "$plugin/hooks/hooks.json" "$plugin/hooks.json" <<'PY' && { pass=$((pass+1)); echo "PASS matchers equal (Bash / run_command aside)"; } || { failn=$((failn+1)); echo "FAIL matchers differ"; }
import json, sys
def m(path, key, shell):
    e = [x for x in json.load(open(path))[key]["PreToolUse"] if any("merge-guard.sh" in h["command"] for h in x["hooks"])]
    assert len(e) == 1, path
    parts = e[0]["matcher"].split("|")
    assert parts[0] == shell and "mcp__ccd_pr__set_auto_merge" in parts, parts
    return sorted(parts[1:])
assert m(sys.argv[1], "hooks", "Bash") == m(sys.argv[2], "coordinator-hooks", "run_command")
PY

rm -rf "${w:?}"
echo "passed $pass, failed $failn"
[[ $failn -eq 0 ]]
