#!/usr/bin/env bash
# Count the stops the Stop guards let through at their block cap (#153): next-guard,
# rotation-guard and report-guard append one line "<UTC time> <guard> <session> <key>" to
# $COORD_HOME/give-ups.log (lib.sh give_up). A rule let through that way stays visible here.
# Usage: give-ups.sh [YYYY-MM-DD]   count since that day (UTC; default: 7 days ago)
# One line: "give-ups since <date>: <n>", then " (<guard> <n>, ...)" when n > 0. No log: 0.
# Exit 0, or 2 on a bad date.
set -euo pipefail

# shellcheck source=../hooks/lib.sh
. "$(dirname "$0")/../hooks/lib.sh"

since="${1:-}"
if [[ -z "$since" ]]; then
  since="$(date -u -v-7d +%Y-%m-%d 2>/dev/null || date -u -d '7 days ago' +%Y-%m-%d)"
fi
[[ "$since" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || { echo "usage: give-ups.sh [YYYY-MM-DD]" >&2; exit 2; }
log="$COORD_HOME/give-ups.log"
[[ -r "$log" && -f "$log" ]] || { echo "give-ups since $since: 0"; exit 0; }
awk -v s="$since" '
  $1 >= s { n++; g[$2]++ }
  END {
    out = "give-ups since " s ": " n + 0
    if (n) { sep = " ("; for (k in g) { out = out sep k " " g[k]; sep = ", " } out = out ")" }
    print out
  }' "$log"
