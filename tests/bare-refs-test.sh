#!/usr/bin/env bash
# hooks/bare-refs.sh (#151): the Stop hook counts bare issue / PR numbers of a registered
# coordinator's final message, the next prompt says so once. A case per ignored context and per
# bare form. Temporary COORDINATOR_HOME; no gh, no network.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
plugin="$root/plugins/coordinator"; h="$plugin/hooks/bare-refs.sh"
w="$root/tests/.work/bare-refs"; rm -rf "${w:?}"; mkdir -p "$w/ledger" "$w/bin"
export COORDINATOR_HOME="$w/home"
touch "$w/ledger/COORDINATION.md"
bash "$plugin/scripts/register.sh" c1 "$w/ledger" >/dev/null
st="$COORDINATOR_HOME/state/c1"

pass=0; failn=0
ok()  { pass=$((pass+1)); echo "PASS $1"; }
bad() { failn=$((failn+1)); echo "FAIL $1: ${2:-}"; }
eq()  { [[ "$2" == "$3" ]] && ok "$1" || bad "$1 (want: $2)" "$3"; }

payload() { # <sid> <message> [continued]
  python3 -I -c 'import json,sys; print(json.dumps({"session_id":sys.argv[1],"hook_event_name":"Stop","stop_hook_active":sys.argv[3]=="true","last_assistant_message":sys.argv[2]}))' "$1" "$2" "${3:-false}"
}
run() { # <mode>, payload on stdin: stdout+stderr; a non-zero exit shows
  bash "$h" "$1" 2>&1 || echo "EXIT $?"
}
state() { cat "$st/bare-refs" 2>/dev/null || true; }
msg() { # <message> [continued]: one Stop of c1; it must print nothing
  local out; out="$(payload c1 "$1" "${2:-false}" | run stop)"
  [[ -z "$out" ]] || bad "stop printed something" "$out"
}
case_() { # <name> <expected state, "" = nothing> <message>
  rm -rf "${st:?}"; msg "$3"; eq "$1" "$2" "$(state)"
}
prompt() { printf '{"session_id":"%s","hook_event_name":"UserPromptSubmit","prompt":"hi"}' "$1" | run prompt; }

echo "--- bare forms"
case_ "#N"                       "1 #151"       'Merged #151.'
case_ "see #151"                 "1 #151"       'see #151'
case_ "at line start"            "1 #151"       '#151 is merged'
case_ "repo#N"                   "1 kit#12"     'Merged kit#12 today'
case_ "owner/repo#N"             "1 o/r.js#12"  'Merged o/r.js#12 today'
case_ "three, example first"     "3 #1"         '(#1), kit#2 and o/r#3'
case_ "range"                    "2 #1"         '#1-#3'
case_ "after a dash or dots"     "2 #5"         'fix-#5 and ...#6'
case_ "after a code span"        "1 #5"         'run `x` for #5'
case_ "after a code block"       "1 #5"         $'```\n#4\n```\nthen #5'
case_ "next to a link"           "1 #5"         '[kit#4](https://e.com/4 "t") and #5'
case_ "bracket without a target" "1 #5"         'status [#5] open'
case_ "list continuation"        "1 #5"         $'- item\n\n    still #5'
case_ "colour-like, no property" "1 #333"       'see #333'
case_ "4 digits after property"  "1 #1234"      'color: broke in #1234'
case_ "heading with a ref"       "1 #7"         '## Fix for #7'

echo "--- ignored contexts"
case_ "code span"                ""  'the `#151` token'
case_ "double backtick span"     ""  'the ``a ` #151`` token'
case_ "fenced block"             ""  $'```sh\ngh pr view #151\n```'
case_ "unclosed fence"           ""  $'~~~\n#151'
case_ "indented block"           ""  $'text\n\n    #151'
case_ "html code"                ""  '<code>#151</code>'
case_ "link with title"          ""  '[kit#151](https://github.com/o/kit/issues/151 "Fix #3 (now)")'
case_ "link without title"       ""  '[#151](https://github.com/o/kit/issues/151)'
case_ "text inside a link"       ""  '[the fix [x] for #151](u)'
case_ "url fragment"             ""  'see https://e.com/page#12 and www.e.com/#3'
case_ "url without scheme"       ""  'see e.com/page/#12'
case_ "autolink"                 ""  '<https://e.com/a#12>'
case_ "reference link, full"     ""  $'[PR #1][p]\n\n[p]: https://e.com/1 "PR #1"'
case_ "reference link, short"    ""  $'[kit#1] and [#2][]\n\n[kit#1]: u\n[#2]: u'
case_ "html entity"              ""  'a &#123; b &#x1F600; c'
case_ "css colour 3"             ""  'color: #333'
case_ "css colour 6"             ""  '  border: 1px solid #112233;'
case_ "css custom property"      ""  '--brand-bg: #000'
case_ "heading"                  ""  '# 1'
case_ "C#"                       ""  'written in C# and C#12'
case_ "no ref"                   ""  'all good'

echo "--- state and reminder"
rm -rf "${st:?}"
msg 'see #151 and kit#2'
msg 'and #9'
eq "counts add up across stops" "3 #151" "$(state)"
out="$(prompt c1)"
python3 -I -c 'import json,sys
t=json.loads(sys.argv[1])["hookSpecificOutput"]["additionalContext"]
assert "\n" not in t and "3 bare" in t and "#151" in t and "[repo#N](url \"title\")" in t' "$out" \
  && ok "next prompt: one line with count, example and format" || bad "reminder" "$out"
eq "the prompt after: nothing" "" "$(prompt c1)"
[[ ! -e "$st/bare-refs" ]] && ok "file deleted" || bad "file kept"
for junk in 'x #1' '2 #1 $(x)' $'1 #1\n2 #2' '0 #1' ''; do
  printf '%s\n' "$junk" >"$st/bare-refs"
  eq "malformed file: silent" "" "$(prompt c1)"
  [[ ! -e "$st/bare-refs" ]] && ok "malformed file deleted" || bad "malformed file kept" "$junk"
done

echo "--- with a second Stop hook that blocks"
rm -rf "${st:?}"; mkdir -p "$st"; echo "o/r#12 2026-01-01T00:00:00Z" >"$st/pending-next"
p="$(payload c1 'merged #12, see #13')"
other="$(printf '%s' "$p" | bash "$plugin/hooks/next-guard.sh")"
[[ "$other" == *'"decision":"block"'* ]] && ok "the other hook blocks" || bad "no block" "$other"
eq "this one adds no output" "" "$(printf '%s' "$p" | run stop)"
msg 'done, nothing else' true
eq "block, clean continuation: the first count stays" "2 #12" "$(state)"
msg 'again #13, plus #14' true
eq "continuation: only the new ref is added" "3 #12" "$(state)"
msg 'next turn #13'
eq "next turn counts it again" "4 #12" "$(state)"
[[ "$(prompt c1)" == *'4 bare'* ]] && ok "the next prompt still gets the line" || bad "no line"
rm -f "$st/pending-next"

echo "--- fail open, registration"
rm -rf "${st:?}"
for p in 'not json #1' '' '{"session_id":"c1"' '{"session_id":"c1"}' '{"session_id":"c1","transcript_path":"/nonexistent"}'; do
  eq "broken payload allowed, silent" "" "$(printf '%s' "$p" | run stop)"
  eq "broken payload, prompt silent" "" "$(printf '%s' "$p" | run prompt)"
done
eq "nothing recorded" "" "$(state)"
eq "unregistered: stop silent" "" "$(payload u1 'see #1' | run stop)"
[[ ! -e "$COORDINATOR_HOME/state/u1" ]] && ok "unregistered: no state" || bad "state written"
mkdir -p "$COORDINATOR_HOME/state/u1"; echo "1 #1" >"$COORDINATOR_HOME/state/u1/bare-refs"
eq "unregistered: prompt silent" "" "$(prompt u1)"

echo "--- no network"
printf '#!/bin/sh\necho called >>"%s"\nexit 1\n' "$w/gh-calls" >"$w/bin/gh"; cp "$w/bin/gh" "$w/bin/curl"; chmod +x "$w/bin/"*
rm -rf "${st:?}"
payload c1 'see #1' | PATH="$w/bin:$PATH" COORDINATOR_GH="$w/bin/gh" bash "$h" stop
[[ "$(state)" == "1 #1" && ! -e "$w/gh-calls" ]] && ok "runs without gh" || bad "gh or curl used" "$(state)"
grep -nwE 'gh|curl|git fetch' "$h" && bad "script names gh, curl or git fetch" || ok "script has no gh, curl, git fetch"

echo "--- transcript fallback"
tr_() { # <records as python list>: write a transcript, run Stop without last_assistant_message
  rm -rf "${st:?}"
  python3 -I -c '
import json, sys
U = lambda t: {"type": "user", "message": {"content": t}}
A = lambda *b: {"type": "assistant", "message": {"content": list(b)}}
T = lambda t: {"type": "text", "text": t}
send = {"type": "tool_use", "name": "SendMessage", "input": {"message": "PR #99"}}
result = U([{"type": "tool_result", "content": "#98"}])
meta = dict(U("Stop hook feedback: #97"), isMeta=True)
for r in eval(sys.argv[1]):
    print(json.dumps(r))' "$1" >"$w/t.jsonl"
  eq "transcript: stop silent" "" "$(printf '{"session_id":"c1","transcript_path":"%s"}' "$w/t.jsonl" | run stop)"
}
tr_ '[U("go #1"), A(T("old #2")), U("again"), A(T("see #3")), A(send), result, meta, A(T("and #4"))]'
eq "all assistant text after the last user message; no tool input or result" "2 #3" "$(state)"
tr_ '[U("go"), A(T("see #3")), U("thanks")]'
eq "assistant text before the last user entry: nothing" "" "$(state)"

echo "--- Antigravity"
rm -rf "${st:?}"
p='{"conversationId":"c1","hookEventName":"Stop","last_assistant_message":"see #1"}'
eq "stop: only the decision" '{"decision":"stop"}' "$(printf '%s' "$p" | run stop)"
eq "stop, broken payload: only the decision" '{"decision":"stop"}' "$(printf '{"conversationId":"c1",' | run stop)"
eq "stop records nothing" "" "$(state)"
eq "prompt: {}" '{}' "$(printf '{"conversationId":"c1","hookEventName":"PreInvocation"}' | run prompt)"

rm -rf "${w:?}"
echo "passed $pass, failed $failn"
[[ $failn -eq 0 ]]
