#!/usr/bin/env bash
# token-report.py on a fixture: duplicate streamed messages count once, subagents are named
# from their meta file, tool calls and the largest result are reported; cost comes from
# process-report.py's PRICES, with 1-hour cache writes priced at 2x input (#154).
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
script="$root/plugins/coordinator/scripts/token-report.py"
fx="$root/tests/fixtures/token-report/s1.jsonl"
pass=0; failn=0
ok() { pass=$((pass+1)); echo "PASS $1"; }
bad() { failn=$((failn+1)); echo "FAIL $1"; }
json="$(python3 -I "$script" "$fx" --json)"
python3 -I - "$json" <<'PY' && ok "json report" || bad "json report"
import json, sys
r = json.loads(sys.argv[1])
s = next(x for x in r if x["name"].startswith("session"))
a = next(x for x in r if "Agent: demo #1" in x["name"])
assert s["calls"] == 2, s            # m1 streamed twice counts once
assert s["cr"] == 3000 and s["cw"] == 500 and s["out"] == 30, s
assert s["tools"] == {"Bash": 1, "Poll": 1}, s["tools"]
assert s["biggest_results"][0]["chars"] == 5000, s["biggest_results"]
assert a["calls"] == 1 and a["cr"] == 300 and "oneoff-builder" in a["name"], a
PY
json2="$(python3 -I "$script" "$root/tests/fixtures/token-report/s2.jsonl" --json)"
python3 -I - "$json2" <<'PY' && ok "one price table: 1-hour cache writes at 2x, 5-minute at 1.25x" || bad "one price table: 1-hour cache writes at 2x, 5-minute at 1.25x"
import json, sys
s = json.loads(sys.argv[1])[0]
# opus-5-5: in 1000*4 + out 100*20 + read 10000*0.2 + 5-min 1000*4*1.25 + 1-hour 1000*4*2 = 21000 per 1e6
assert s["cw_1h"] == 1000 and abs(s["cost"] - 0.021) < 1e-9, s
assert s["unpriced"] == 1, s
PY
grep -q "W = {" "$script" && bad "no second price table in token-report.py" || ok "no second price table in token-report.py"
text="$(python3 -I "$script" "$fx" --top 3)"
grep -q "Agent: demo #1" <<<"$text" && ok "table names the subagent" || bad "table names the subagent"
grep -q "Largest tool results" <<<"$text" && ok "table lists largest results" || bad "table lists largest results"
python3 -I "$script" >/dev/null 2>&1 && bad "no argument exits non-zero" || ok "no argument exits non-zero"
rm -rf "$root/plugins/coordinator/scripts/__pycache__"
python3 "$script" "$fx" --json >/dev/null
[[ -e "$root/plugins/coordinator/scripts/__pycache__" ]] && bad "token-report leaves no __pycache__" || ok "token-report leaves no __pycache__"
echo "token-report: $pass passed, $failn failed"
[[ $failn -eq 0 ]]
