#!/usr/bin/env bash
# The plugin's parts agree with each other: every command is a thin wrapper around a procedure
# of the skill, the skill routes plain language to every procedure, the skill listing text
# fits the size cap, and every file the skill names exists.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
plugin="$root/plugins/coordinator"
skill="$plugin/skills/coordinator"
pass=0; failn=0
ok() { pass=$((pass+1)); echo "PASS $1"; }
bad() { failn=$((failn+1)); echo "FAIL $1"; }

for cmd in "$plugin"/commands/*.md; do
  name="$(basename "$cmd" .md)"
  [[ -f "$skill/references/procedures/$name.md" ]] && ok "procedure exists for /coordinator:$name" || bad "no procedure for command $name"
  grep -q "references/procedures/$name.md" "$cmd" && ok "command $name points at its procedure" || bad "command $name does not point at its procedure"
  grep -q "references/procedures/$name.md\|\`$name.md\`" "$skill/SKILL.md" && ok "skill routes to $name" || bad "skill does not mention procedure $name"
done
for proc in "$skill"/references/procedures/*.md; do
  name="$(basename "$proc" .md)"
  [[ -f "$plugin/commands/$name.md" ]] && ok "command exists for procedure $name" || bad "no command for procedure $name"
  if grep -q 'CLAUDE_PLUGIN_ROOT\|CLAUDE_SESSION_ID\|\$ARGUMENTS' "$proc"; then
    bad "procedure $name uses a substitution variable (only SKILL.md and commands are substituted)"
  else ok "procedure $name has no substitution variable"; fi
done

python3 -I - "$skill" <<'PY' && ok "skill listing text fits the cap and named files exist" || bad "skill frontmatter or named files"
import os, re, sys
skill = sys.argv[1]
text = open(os.path.join(skill, "SKILL.md"), encoding="utf-8").read()
m = re.match(r"---\n(.*?)\n---\n", text, re.S)
assert m, "no frontmatter"
front = m.group(1)
desc = re.search(r"^description: (.*)$", front, re.M)
when = re.search(r"^when_to_use: (.*)$", front, re.M)
assert desc, "no description"
total = len(desc.group(1)) + (len(when.group(1)) if when else 0)
assert total <= 1536, f"description + when_to_use is {total} characters, cap 1536"
for var in ("${CLAUDE_PLUGIN_ROOT}", "${CLAUDE_SESSION_ID}", "${CLAUDE_SKILL_DIR}"):
    assert var in text, f"SKILL.md must give {var} under Paths"
missing = []
for rel in sorted(set(re.findall(r"`(references/[A-Za-z0-9_./-]+\.md)`", text))):
    if not os.path.isfile(os.path.join(skill, rel)):
        missing.append(rel)
for group, names in re.findall(r"`(references/(?:packs|templates)/)`: ((?:`[A-Za-z0-9_.-]+\.md`[,. \n]*)+)", text):
    for n in re.findall(r"`([A-Za-z0-9_.-]+\.md)`", names):
        if not os.path.isfile(os.path.join(skill, group, n)):
            missing.append(group + n)
assert not missing, f"named but missing: {missing}"
PY

python3 -I - "$plugin" "$root" <<'PY' && ok "the two plugin.json files agree" || bad "manifest mismatch"
import json, os, sys
plugin, root = sys.argv[1:3]
p = json.load(open(os.path.join(plugin, ".claude-plugin", "plugin.json")))
ag_p = json.load(open(os.path.join(plugin, "plugin.json")))
ag_h = json.load(open(os.path.join(plugin, "hooks.json")))
assert p["name"] == ag_p["name"], "manifest names differ"
assert p["version"] == ag_p["version"], "Claude and Antigravity plugin.json versions differ"
assert "coordinator-hooks" in ag_h, "Antigravity root hooks.json missing coordinator-hooks"
assert not os.path.exists(os.path.join(root, ".claude-plugin", "market" + "place.json")), "the kit has no marketplace file (#130)"
assert p["version"].count(".") == 2, "version is not x.y.z"
PY

# The context thresholds have one set of defaults (soft 250k, hard 400k) wherever they are
# stated (each file that states them names both), and the per-issue handover rule reads the same in every place that gives it.
for f in scripts/check-context.sh skills/coordinator/references/sessions.md skills/coordinator/references/profile.md \
         skills/coordinator/references/templates/unit-brief.md agents/oneoff-builder.md; do
  if grep -q '250k' "$plugin/$f" && grep -q '400k' "$plugin/$f"; then ok "$f states the 250k/400k defaults"
  else bad "$f does not state both defaults 250k and 400k"; fi
done
for f in references/sessions.md references/procedures/handover.md references/templates/unit-brief.md; do
  tr '\n' ' ' <"$skill/$f" | tr -s ' ' | grep -q 'no handover file' && ok "$f gives the per-issue handover rule" \
    || bad "$f does not give the per-issue handover rule (no handover file; at hard, into the PR)"
done

# Sessions are top-level peers: starters detach what they start, agents report by message to
# the coordinator by name, the app setting auto_archive_on_pr_close is checked at registration,
# and the coordinator archives a per-issue agent's session after merging its PR.
has() { tr '\n' ' ' <"$skill/$1" | tr -s ' ' | grep -q -- "$2"; }
# The rule lives in sessions.md (nested = get_session shows parentSessionId, no detached: true);
# the brief names the call because it is pasted into briefs; the others link to sessions.md.
for f in references/sessions.md references/templates/unit-brief.md; do
  has "$f" 'detach_session' && ok "$f says to detach sessions to the top level" \
    || bad "$f does not name detach_session"
done
for f in references/sessions.md references/templates/unit-brief.md; do
  has "$f" 'parentSessionId' && has "$f" 'detached: true' && ok "$f says how to tell a nested session" \
    || bad "$f does not say how to tell a nested session (parentSessionId, detached: true)"
done
has references/templates/unit-brief.md 'zsh' && has references/templates/unit-brief.md 'bash 3.2' \
  && ok "unit-brief.md has the macOS shell notes" || bad "unit-brief.md lacks the macOS shell notes (zsh, bash 3.2)"
for f in references/sessions.md references/roles.md references/templates/PROFILE.md \
         references/templates/unit-brief.md references/templates/platform-brief.md \
         references/templates/qa-brief.md ../../agents/oneoff-builder.md; do
  has "$f" 'Coordinator: <project>\|Coordinator: {{PROJECT_NAME}}' && ok "$f names the coordinator session reports go to" \
    || bad "$f does not name \"Coordinator: <project>\" as where reports go"
done
for f in SKILL.md references/procedures/coordinator-register.md references/procedures/kickoff.md \
         references/procedures/adopt.md references/procedures/audit.md references/templates/PROFILE.md; do
  has "$f" 'auto_archive_on_pr_close' && ok "$f names the setting auto_archive_on_pr_close" \
    || bad "$f does not name auto_archive_on_pr_close"
done
has references/procedures/coordinator-register.md 'get_settings' \
  && has references/procedures/coordinator-register.md 'set_setting' \
  && ok "coordinator-register reads the setting and asks the owner to turn it off" \
  || bad "coordinator-register does not read (get_settings) and change (set_setting) the setting"
has references/sessions.md 'archive_session' && ok "sessions.md archives a per-issue agent's session after its merge" \
  || bad "sessions.md does not name archive_session"
for f in references/sessions.md references/procedures/review-merge.md; do
  has "$f" 'archived only' && ok "$f archives a standing session only on rotation" \
    || bad "$f does not say a standing session is archived only on rotation"
done
for f in references/profile.md references/roles.md references/sessions.md; do
  has "$f" 'archive.\{0,30\}per-issue\|per-issue.\{0,60\}archived by the coordinator' \
    && ok "$f: the coordinator archives per-issue sessions" || bad "$f does not say the coordinator archives per-issue sessions"
done
for f in references/procedures/handover.md references/templates/handover.md references/sessions.md; do
  has "$f" 'coordinator archives a `per-issue` session right after its PR merges' \
    && ok "$f: handover before the last merge, since the coordinator archives right after" \
    || bad "$f does not tie the handover timing to the coordinator's archive"
done
# unbind_pr survives only as the fallback for a setting still on
for f in SKILL.md references/workflow.md references/procedures/review-merge.md \
         references/procedures/coordinator-register.md; do
  if tr '\n' ' ' <"$skill/$f" | tr -s ' ' | grep -o '.\{0,250\}unbind_pr' | grep -qv 'still on\|stays on\|setting is still'; then
    bad "$f names unbind_pr outside the setting-still-on fallback"
  else ok "$f: unbind_pr only as a fallback"; fi
done
grep -q 'merge-reminder.sh' "$plugin/hooks/hooks.json" && ok "hooks.json wires the merge reminder" \
  || bad "hooks.json does not wire merge-reminder.sh" 
for f in references/sessions.md references/procedures/handover.md; do
  has "$f" 'never started by the session it replaces' && ok "$f: a replacement is not started by the session it replaces" \
    || bad "$f lacks the replacement-starter rule"
  has "$f" '(old)' && ok "$f: the old session gives up its name before the replacement takes it" \
    || bad "$f does not rename the old session \"<name> (old)\""
done
has references/procedures/coordinator-register.md 'set_session_title' \
  && has references/procedures/coordinator-register.md 'only live session with that name' \
  && ok "coordinator-register names the session and checks the name is unique" \
  || bad "coordinator-register does not set and check the name \"Coordinator: <project>\""
for f in kickoff adopt; do
  grep -q 'coordinator-register' "$skill/references/procedures/$f.md" && ok "$f reaches the naming step through coordinator-register" \
    || bad "$f does not follow coordinator-register"
done
has references/templates/unit-brief.md 'final answer is the report' && ok "unit-brief gives the subagent fallback's report" \
  || bad "unit-brief lacks the subagent exception"
has references/templates/unit-brief.md 'handover written' && ok "unit-brief reports \"handover written\"" \
  || bad "unit-brief does not report \"handover written\""
has references/pitfalls.md 'Nested chains on rotation' && has references/pitfalls.md 'archived with its PR' \
  && has references/pitfalls.md 'auto_archive_on_pr_close' && has references/pitfalls.md 'any `gh` touch\|touches with `gh`' \
  && ok "pitfalls record nested chains and PR auto-archive" || bad "pitfalls miss nested chains or PR auto-archive"


# One issue, one full lifecycle (0.7.0): agents take one issue, report "PR ready" with their
# context and wait for "PR #N merged. Next: ..."; the coordinator sends that in the merge turn,
# and hooks enforce it.
for f in references/templates/unit-brief.md ../../agents/oneoff-builder.md \
         references/procedures/review-merge.md; do
  has "$f" 'PR #<n> merged. Next:' && ok "$f gives the merge notice \"PR #<n> merged. Next: ...\"" \
    || bad "$f does not give the merge notice format"
done
for f in references/templates/unit-brief.md ../../agents/oneoff-builder.md references/sessions.md; do
  has "$f" 'Context: <k tokens>' && ok "$f: reports end with Context: <k tokens>" \
    || bad "$f does not end reports with \"Context: <k tokens>\""
done
for f in references/templates/unit-brief.md SKILL.md references/roles.md \
         references/profile.md ../../agents/oneoff-builder.md; do
  has "$f" 'one issue at a time\|One issue at a time\|ONE issue\|one full lifecycle\|One task, one full lifecycle' \
    && ok "$f: one issue at a time" || bad "$f does not say one issue at a time"
done
has references/sessions.md 'working on its issue or waiting on the coordinator' \
  && ok "sessions.md: an agent is working or waiting on the coordinator" || bad "sessions.md lacks working-or-waiting"
has references/procedures/review-merge.md 'same turn as the merge' \
  && has references/procedures/review-merge.md 'get_usage' \
  && has references/procedures/review-merge.md 'next-clear.sh' \
  && ok "review-merge step 9: context, Next message in the merge turn, escape hatch" \
  || bad "review-merge step 9 lacks the same-turn Next message, get_usage or next-clear.sh"
has references/procedures/review-merge.md 'reports "PR ready" again and waits again' \
  && ok "review-merge: after findings the agent fixes, reports and waits" || bad "review-merge: findings loop not stated"
python3 -I - "$skill/references/procedures/review-merge.md" <<'PY' \
  && ok "review-merge sends the merge notice before archiving" || bad "review-merge archives before the merge notice"
import sys
s = " ".join(open(sys.argv[1], encoding="utf-8").read().split("\n6. **Merge**", 1)[1].split("\n7. ", 1)[0].split())
assert s.index("send it the merge notice") < s.index("archive its session")
PY
has references/procedures/review-merge.md 'keep the issue in its `ROADMAP.md` group, with `DONE ` first' \
  && ok "review-merge: a merged issue stays in its group, DONE first" || bad "review-merge does not keep a merged issue in its group as DONE"
has references/pitfalls.md 'Both sides waited after a merge' && ok "pitfalls record the post-merge stall" \
  || bad "pitfalls miss the post-merge stall"
for phrase in 'continue without asking' 'Tell the agent nothing about the merge' 'Silence means' \
              'next two or three' 'next one or two in order' \
              'three at once' 'runs as its own session' 'remove the issue from `ROADMAP' 'remove the item'; do
  if grep -rqi -- "$phrase" "$plugin"; then bad "the kit still says \"$phrase\""; else ok "the kit no longer says \"$phrase\""; fi
done
has references/procedures/handover.md 'next-clear.sh" <session> --handover' \
  && has references/procedures/handover.md '--add <owner/repo#N>' \
  && has references/templates/handover.md 'Pending Next' \
  && ok "handover carries pending Next PRs to the replacement" || bad "handover does not carry pending Next PRs over"
has references/procedures/review-merge.md 'whoever receives it' \
  && ok "review-merge: any message with the notice clears it, whoever receives it" || bad "review-merge does not say the notice clears whatever the recipient"
has references/procedures/review-merge.md 'autoMergeRequest' \
  && ok "review-merge checks queued auto-merges before sending Next" || bad "review-merge does not check queued --auto merges"
for h in next-sent.sh next-guard.sh; do
  grep -q "$h" "$plugin/hooks/hooks.json" && ok "hooks.json wires $h" || bad "hooks.json does not wire $h"
done
python3 -I - "$plugin/hooks/hooks.json" <<'PY2' && ok "hooks.json: Stop runs next-guard, SendMessage tools run next-sent" || bad "hooks.json event wiring"
import json, sys
h = json.load(open(sys.argv[1]))["hooks"]
assert any("next-guard.sh" in x["command"] for e in h["Stop"] for x in e["hooks"])
m = [e["matcher"] for e in h["PostToolUse"] if any("next-sent.sh" in x["command"] for x in e["hooks"])]
assert m and "SendMessage" in m[0] and "mcp__ccd_session_mgmt__send_message" in m[0]
PY2

# Rotation guard (#47): wired on both runtimes for the prompt and the Stop event, and the
# coordinator's soft / hard meaning is stated where the rules live.
python3 -I - "$plugin" <<'PY4' && ok "rotation guard wired: Claude UserPromptSubmit+Stop, Antigravity PreInvocation+Stop via ag-chain" || bad "rotation guard wiring"
import json, os, sys
p = sys.argv[1]
h = json.load(open(os.path.join(p, "hooks", "hooks.json")))["hooks"]
assert any("rotation-guard.sh\" prompt" in x["command"] for e in h["UserPromptSubmit"] for x in e["hooks"])
assert any("rotation-guard.sh\" stop" in x["command"] for e in h["Stop"] for x in e["hooks"])
a = json.load(open(os.path.join(p, "hooks.json")))["coordinator-hooks"]
pre = " ".join(x["command"] for x in a["PreInvocation"]); st = " ".join(x["command"] for x in a["Stop"])
assert "ag-chain.sh prompt" in pre and "ci-watch-reminder.sh" in pre and "rotation-guard.sh:prompt" in pre
assert "ag-chain.sh stop" in st and "next-guard.sh" in st and "rotation-guard.sh:stop" in st
PY4
has references/procedures/handover.md 'Context thresholds and rotation' && ok "handover points at the thresholds' home" || bad "handover does not point at sessions.md thresholds"
for f in references/sessions.md; do
  tr '\n' ' ' <"$skill/$f" | tr -s ' ' | grep -q 'next owner desktop turn' && tr '\n' ' ' <"$skill/$f" | tr -s ' ' | grep -qi 'in this turn' \
    && ok "$f defines the coordinator's soft and hard" || bad "$f does not define coordinator soft (next owner desktop turn) / hard (in this turn)"
done
# #48: the manual "measure every context on every owner message" rule is gone. The coordinator's
# context is measured by the rotation guard, an agent's before its Next (review-merge step 9);
# no procedure, hook or script text asks for a measurement on every owner message.
hits=$(cd "$plugin" && for f in $(find skills/coordinator -name '*.md') hooks/*.sh scripts/*.sh; do
  tr '\n' ' ' <"$f" | tr -s ' ' | grep -iE 'measure[^.]*(every|each) owner message|(every|each) owner message[^.]*measure' >/dev/null && echo "$f"; done; true)
[ -z "$hits" ] && ok "no procedure, hook or script measures contexts on every owner message" || bad "manual per-message measuring rule still in: $hits"
step3=$(awk '/^## First thing in every session/{on=1} on && /^3\. /{p=1} p && /^4\. /{exit} p' "$skill/SKILL.md" | tr '\n' ' ')
case "$step3" in *"rotation guard"*"review-merge.md"*"step 9"*) ok "SKILL First thing step 3 points to the rotation guard and review-merge step 9" ;;
  *) bad "SKILL First thing step 3 does not point to the rotation guard and review-merge step 9" ;; esac
has references/procedures/handover.md 'running: <agent>, <task>' && ok "handover: running subagents go into the note" || bad "handover does not list running subagents"


# Agents report on push, the coordinator owns the CI wait (0.8.0): "PR ready" goes out once the
# PR is pushed and the local gate is green, with head SHA and CI state; agents never wait for
# CI; the coordinator starts scripts/ci-watch.sh in the background on every "PR ready".
for f in references/templates/unit-brief.md ../../agents/oneoff-builder.md \
         references/procedures/review-merge.md; do
  has "$f" '[Nn]ever wait for CI\|never waiting for CI\|never waits for CI' \
    && ok "$f: agents never wait for CI" || bad "$f does not say agents never wait for CI"
  has "$f" 'head SHA\|<head sha>' && ok "$f: the report or watch names the head SHA" \
    || bad "$f does not name the head SHA"
done
has references/templates/unit-brief.md 'local gate' && ok "unit-brief: reports on the local gate" || bad "unit-brief does not speak of the local gate"
has ../../hooks/session-start.sh 'templates/unit-brief\.md' && has ../../hooks/session-start.sh 'rules 4, 10 and 11' \
  && ok "session-start points at the brief's report and wait rules" || bad "session-start does not point at unit-brief.md rules 4, 10 and 11"
for f in references/templates/platform-brief.md references/templates/qa-brief.md references/roles.md \
         references/profile.md; do
  has "$f" 'unit-brief\(\.md\)\?.\{0,40\}rules 4, 10 and 11' && ok "$f points at the brief's report and wait rules" \
    || bad "$f does not point at unit-brief.md rules 4, 10 and 11"
done
for f in references/procedures/review-merge.md references/roles.md \
         references/profile.md references/pitfalls.md; do
  has "$f" 'ci-watch.sh' && ok "$f names scripts/ci-watch.sh" || bad "$f does not name ci-watch.sh"
done
has references/procedures/review-merge.md 'run_in_background' \
  && has references/procedures/review-merge.md 'new watch for the new head\|new CI watch for the new head' \
  && has references/procedures/review-merge.md 'only when CI is green on the reported head' \
  && ok "review-merge: background watch, a new watch after fixes, merge on green reported head" \
  || bad "review-merge lacks the background watch, re-watch after fixes or the merge condition"
for phrase in 'must be green before you report. Paste' 'Report "PR ready" when the gate is green' \
              'PR ready and gate green' 'PR ready, gate$' 'Agents own their PR until the gate is green'; do
  if grep -rq -- "$phrase" "$plugin"; then bad "the kit still says \"$phrase\""; else ok "the kit no longer says \"$phrase\""; fi
done
has references/pitfalls.md 'Both sides waited for CI' && ok "pitfalls record the CI-wait stall" \
  || bad "pitfalls miss \"Both sides waited for CI\""
ci="$plugin/scripts/ci-watch.sh"
[[ -f "$ci" ]] && ok "scripts/ci-watch.sh exists" || bad "scripts/ci-watch.sh missing"
for word in green red stale-head timeout no-checks run_in_background 'gh pr checks'; do
  grep -q -- "$word" "$ci" && ok "ci-watch.sh documents $word" || bad "ci-watch.sh does not document $word"
done
grep -q 'ci-watch-reminder.sh' "$plugin/hooks/hooks.json" && ok "hooks.json wires ci-watch-reminder.sh" \
  || bad "hooks.json does not wire ci-watch-reminder.sh"
python3 -I - "$plugin/hooks/hooks.json" <<'PY3' && ok "hooks.json: UserPromptSubmit and inbox tools run ci-watch-reminder" || bad "hooks.json ci-watch-reminder wiring"
import json, sys
h = json.load(open(sys.argv[1]))["hooks"]
assert any("ci-watch-reminder.sh" in x["command"] for e in h["UserPromptSubmit"] for x in e["hooks"])
m = [e["matcher"] for e in h["PostToolUse"] if any("ci-watch-reminder.sh" in x["command"] for x in e["hooks"])]
assert m and "ReadNotifications" in m[0] and "FetchInboxMessage" in m[0]
PY3
grep -q '^- \*\*0\.11\.0\*\*' "$root/CHANGELOG.md" && grep -q '^- \*\*0\.11\.1\*\*' "$root/CHANGELOG.md" && grep -q '^- \*\*0\.12\.0\*\*' "$root/CHANGELOG.md" && grep -q '^- \*\*0\.14\.0\*\*' "$root/CHANGELOG.md" && grep -q '^- \*\*0\.14\.1\*\*' "$root/CHANGELOG.md" && grep -q '^- \*\*0\.15\.0\*\*' "$root/CHANGELOG.md" && grep -q '^- \*\*0\.15\.1\*\* (2026-12-05)' "$root/CHANGELOG.md" && grep -q '^- \*\*0\.15\.2\*\* (2026-12-06)' "$root/CHANGELOG.md" && grep -q '^- \*\*0\.15\.3\*\* (2026-12-06)' "$root/CHANGELOG.md" && grep -q '^- \*\*0\.16\.0\*\* (2026-12-07)' "$root/CHANGELOG.md" && grep -q '^- \*\*0\.16\.1\*\* (2026-12-07)' "$root/CHANGELOG.md" && grep -q '^- \*\*0\.17\.0\*\* (2026-12-08)' "$root/CHANGELOG.md" && grep -q '^- \*\*0\.17\.1\*\* (2026-12-08)' "$root/CHANGELOG.md" && grep -q '^- \*\*0\.17\.2\*\* (2026-12-08)' "$root/CHANGELOG.md" && grep -q '^- \*\*0\.18\.0\*\* (2026-12-08)' "$root/CHANGELOG.md" && grep -q '^- \*\*0\.19\.0\*\* (2026-12-13)' "$root/CHANGELOG.md" && grep -q '^- \*\*0\.20\.0\*\* (2026-12-14)' "$root/CHANGELOG.md" && grep -q '"version": "0.20.0"' "$plugin/.claude-plugin/plugin.json" \
  && ok "CHANGELOG.md and plugin.json at 0.20.0" || bad "0.20.0 missing from CHANGELOG.md or plugin.json"
# #147: the history lives in CHANGELOG.md; README only points at it.
grep -q '(CHANGELOG\.md)' "$root/README.md" && ! grep -q '^- \*\*[0-9]*\.[0-9]*\.[0-9]*\*\*' "$root/README.md" \
  && ok "README points at CHANGELOG.md and holds no release entry" || bad "README lacks the CHANGELOG.md link or holds a release entry"
# Agents keep their Claude Code frontmatter (#40): Claude tool names, read-only Reviewer, no model.
# The frontmatter must also load in Antigravity (`agy plugin validate`: valid YAML, tools a list).
python3 -I - "$plugin" <<'PY4' && ok "agents keep Claude Code frontmatter" || bad "agent frontmatter lost its Claude Code tools or names a model"
import os, sys
fm = lambda n: open(os.path.join(sys.argv[1], "agents", n)).read().split("---")[1]
r, b = fm("reviewer.md"), fm("oneoff-builder.md")
assert "\nmodel:" not in r + b and "\neffort:" not in r + b  # inherit (#94)
# tools is a YAML list (Antigravity skips an agent whose comma string is not a list): Claude Code's
# read-only grants, then Antigravity's native read_file / run_command for the same reads.
assert "\ntools: [Read, Grep, Glob, Bash, read_file, run_command]\n" in r and "disallowedTools: Edit, Write" in r
assert "\ntools:" not in b
assert "\ndisallowedTools: Monitor\n" in b and "\nmaxTurns: 200\n" in b  # no timers (#141)
PY4
# #196: an agent past soft. Past hard stays as it was; the agent's limits hold in the brief,
# sessions.md and review-merge; only the owner keeps an agent on new work past soft.
for f in references/sessions.md references/templates/unit-brief.md; do
  has "$f" 'stops\? at the next safe point' && has "$f" 'blocked: rotate' && ok "$f: past hard stops and reports blocked: rotate" \
    || bad "$f changed the past-hard behaviour (safe point, blocked: rotate)"
  has "$f" 'go on here, or rotate' && has "$f" 'midpoint of soft and hard' && ok "$f: the owner decides past soft, asked again at the midpoint" \
    || bad "$f lacks the owner's decision past soft or the midpoint question"
done
has references/sessions.md 'never commits, pushes, opens a PR or messages anyone' && has references/sessions.md 'owner.s requests verbatim' \
  && has references/sessions.md 'never runs a subagent in the background and never starts a session' \
  && ok "sessions.md: the agent's subagent limits and brief" || bad "sessions.md lacks the agent's subagent limits or brief contents"
has references/templates/unit-brief.md 'never commits, pushes, opens a PR or messages' && has references/templates/unit-brief.md "An agent's own subagent" \
  && ok "unit-brief points at the subagent limits" || bad "unit-brief does not point at the subagent limits"
has references/sessions.md 'With no answer: no new issue' && has references/templates/unit-brief.md 'No answer: finish the current issue' \
  && ok "sessions.md and unit-brief: no answer keeps the old default" || bad "sessions.md or unit-brief lacks the no-answer default"
has references/templates/unit-brief.md 'never create an issue' && has references/templates/unit-brief.md 'Do not start that work' \
  && has references/templates/unit-brief.md 'blocked: new work' && ok "unit-brief: new work: goes to the coordinator, never an agent's issue" \
  || bad "unit-brief lacks the new work: rule"
has references/procedures/review-merge.md 'Author past hard' && has references/procedures/review-merge.md 'Next: stand by` and one owner-queue line, never a new issue' \
  && ok "review-merge step 9: no owner answer, no new issue past soft" || bad "review-merge step 9 lacks the past-soft defaults"

# Same-session next issue (0.9.0): the strict conditions are stated where the coordinator and the agent read them.
for f in references/procedures/review-merge.md references/templates/unit-brief.md; do
  has "$f" '(same session)' && ok "$f gives the same-session Next" || bad "$f lacks the same-session Next"
done
for f in references/procedures/review-merge.md; do
  has "$f" '175k' && has "$f" 'cannot start a session' && has "$f" 'fewer than 3' && ok "$f states the 175k, no-start and fewer-than-3 conditions" || bad "$f lacks the 175k / no-start / 3-issue conditions"
done
# C-016 (#23): the same-session cap is a Budgets line, default 175k; no "50% of soft" rule is left.
has references/profile.md 'Same-session cap: 175k' \
  && ok "same-session cap in profile Budgets" || bad "same-session cap missing from profile Budgets"
for f in SKILL.md references/workflow.md references/profile.md references/pitfalls.md references/procedures/review-merge.md references/templates/PROFILE.md; do
  [ -f "$skill/$f" ] && ! grep -q '50% of \(the unit.s \)\?soft' "$skill/$f" && ok "$f has no 50%-of-soft rule" || bad "$f is missing or still has the 50%-of-soft rule"
done
# Coordinator 250k/450k (#142; C-015), C-017 defaults (#24): Reviewer size trigger, one ledger commit per turn.
for pair in 'references/sessions.md|coordinator 250k soft, 450k hard' 'references/profile.md|coordinator soft 250k, hard 450k'; do
  f="${pair%%|*}"
  has "$f" "${pair#*|}" && has "$f" '--role coordinator' && ok "$f gives the coordinator 250k / 450k" || bad "$f lacks the coordinator 250k / 450k"
done
# pitfalls.md tells a past incident.
if grep -r '300k\|300000' "$plugin" | grep -v '/references/pitfalls.md:' >/dev/null || grep '300k' "$root/README.md" >/dev/null; then
  bad "a 300k default is left (#142)"; else ok "no 300k default left (#142)"; fi
! grep -rq 'soft 400k, hard 700k' "$skill" && ok "no 400k / 700k coordinator default left" || bad "an old 700k coordinator default is left"
# #149: the Reviewer on every PR and every new head; no size threshold is left.
for f in references/procedures/review-merge.md references/profile.md \
         references/token-economy.md; do
  has "$f" 'every PR and every new head' && ! has "$f" '400 changed lines' && ! has "$f" '25 hand-written files' \
    && ok "$f: Reviewer on every PR and every new head, no size trigger" || bad "$f keeps a Reviewer size trigger or lacks every PR and every new head"
done
for f in references/state-files.md references/procedures/review-merge.md; do
  has "$f" 'one ledger commit\|one commit' && ok "$f batches ledger commits per turn" || bad "$f lacks one ledger commit per turn"
done
# Archive fallback: two calls, then rename "(old)" and one batched owner line.
has references/sessions.md '(old)' && has references/sessions.md 'Archive finished sessions: <names>' \
  && ok "sessions.md gives the archive fallback (rename (old), one owner line)" \
  || bad "sessions.md does not give the archive fallback (rename \"(old)\", one line \"Archive finished sessions: <names>\")"
has references/procedures/review-merge.md 'archive procedure' && has references/procedures/review-merge.md 'references/sessions.md' \
  && ! grep -q 'archive_session\|Archive finished sessions' "$skill/references/procedures/review-merge.md" \
  && ok "review-merge points at the archive procedure, no restated copy" || bad "review-merge restates or lacks the archive procedure link"
# handover links the archive procedure in sessions.md instead of restating it (one home).
has references/procedures/handover.md 'archive procedure in' && has references/procedures/handover.md 'references/sessions.md' \
  && ! grep -q 'Archive finished sessions' "$skill/references/procedures/handover.md" \
  && ok "handover links the archive procedure, no restated fallback" || bad "handover restates or lacks the archive procedure link"
has ../../scripts/audit-check.sh 'Archive finished sessions' && has ../../scripts/audit-check.sh '(old)' \
  && ok "audit checks the archive line and (old) sessions" || bad "audit does not check the archive line and (old) sessions"
has references/pitfalls.md 'Archive finished sessions: <names>' && ok "pitfalls records the archive fallback" \
  || bad "pitfalls lacks the archive fallback entry"

# Template gaps: Deploy, files with no unit, release notes, pending starts, briefs, review rules.
has references/templates/PROFILE.md '## 9. Deploy' && has references/templates/PROFILE.md 'Deploy-only' \
  && has references/templates/PROFILE.md 'Files with no unit' && ok "PROFILE template has Deploy and Files with no unit" \
  || bad "PROFILE template lacks Deploy / Files with no unit"
has references/templates/ROADMAP.md 'Release notes draft' && ok "ROADMAP template has Release notes draft" || bad "ROADMAP template lacks Release notes draft"
has references/templates/COORDINATION.md 'Pending starts' && ok "COORDINATION template has Pending starts" || bad "COORDINATION template lacks Pending starts"
[[ -f "$skill/references/templates/ops-brief.md" ]] && has references/templates/ops-brief.md 'No PR' \
  && ok "ops-brief template exists" || bad "ops-brief template missing"
has references/templates/unit-brief.md 'Cross-lane mini-exception' && ok "unit-brief has the cross-lane mini-exception" || bad "unit-brief lacks the cross-lane mini-exception"
for f in references/procedures/review-merge.md; do
  has "$f" '[Ff]ix commits' && has "$f" 'fix range' && has "$f" 'contract or migration PR first\|contract or' && ok "$f: Reviewer re-run on fix commits and the risk split" \
    || bad "$f lacks the fix-commit re-review / risk split rule"
done
has references/state-files.md 'waits on <project>#N' && has references/sessions.md 'self-report' \
  && ok "state-files: cross-project items; sessions: measured context" || bad "cross-project item (state-files) or measured context (sessions) missing"
for f in references/procedures/milestone-close.md references/procedures/kickoff.md references/pitfalls.md; do
  has "$f" 'release/vX.Y.Z' && has "$f" 'back-merge' && ok "$f: release standard (release/vX.Y.Z, back-merge)" || bad "$f lacks the release standard"
done
grep -q 'closingIssuesReferences' "$plugin/scripts/merge-pr.sh" && ok "merge-pr.sh closes the linked issue" || bad "merge-pr.sh does not close the linked issue"
# One call per ledger commit (#50): the skill, state files and procedures that commit the
# ledger name ledger-commit.sh; none still asks for a separate lint before the commit.
for f in SKILL.md references/state-files.md references/pitfalls.md \
         references/procedures/audit.md references/procedures/handover.md references/procedures/kickoff.md \
         references/procedures/milestone-start.md references/procedures/review-merge.md \
         references/procedures/status.md references/procedures/ticket.md references/procedures/token-audit.md; do
  has "$f" 'ledger-commit.sh' && ok "$f names ledger-commit.sh" || bad "$f does not name ledger-commit.sh"
done
if grep -rqi -- 'lint, commit and push\|before every ledger commit\|before every commit' "$plugin/skills"; then
  bad "the kit still asks for a separate lint before the ledger commit"
else ok "no separate lint-before-commit step left"; fi
has ../../scripts/audit-check.sh 'install-guards.sh' && ok "audit installs the missing pre-commit hook" \
  || bad "audit does not install the pre-commit hook"
[[ -x "$plugin/scripts/ledger-commit.sh" ]] && ok "scripts/ledger-commit.sh exists" || bad "scripts/ledger-commit.sh missing"
# Merge in one call (#49): review-merge uses merge-pr.sh; #149: no merge by hand, no override of
# the Reviewer's verdict, and the coordinator does not check fix commits instead of the Reviewer.
rm_="references/procedures/review-merge.md"
has "$rm_" 'merge-pr.sh' && has "$rm_" 'no merge by hand' && ! has "$rm_" 'Fallback when the script cannot run' \
  && ! has "$rm_" 'gh pr merge <n>' && has "$rm_" 'No override' && ! has "$rm_" 'check them yourself' \
  && ok "review-merge: merge-pr.sh only, no by-hand fallback, no override" || bad "review-merge keeps a by-hand merge, an override or the coordinator's fix check"
has ../../agents/reviewer.md 'Head: <full head SHA you reviewed>' && has ../../agents/reviewer.md 'PR: <owner/repo>#<n>' \
  && has ../../agents/reviewer.md 'the first three lines exactly' && ok "reviewer: output carries the PR and the full head" || bad "reviewer output lacks PR or Head"
python3 -I -c 'import json,sys; h=json.load(open(sys.argv[1]))["hooks"]["SubagentStop"]; assert any("reviewer-verdict.sh" in x["command"] for e in h for x in e["hooks"])' \
  "$plugin/hooks/hooks.json" && ok "hooks.json runs reviewer-verdict.sh on SubagentStop" || bad "reviewer-verdict.sh not on SubagentStop"
grep -q 'no Reviewer record' "$skill/references/runtimes.md" && ok "runtimes.md lists the Antigravity verdict gap" || bad "runtimes.md lacks the Antigravity verdict gap"
mp="$plugin/scripts/merge-pr.sh"
[[ -x "$mp" ]] && ok "scripts/merge-pr.sh exists" || bad "scripts/merge-pr.sh missing"
for word in '--delete-branch' '--match-head-commit' 'merged. Next:' 'pending_add' 'next_exempt'; do
  grep -q -- "$word" "$mp" && ok "merge-pr.sh has $word" || bad "merge-pr.sh lacks $word"
done
# One home per rule (#60): each rule's key phrase lives in its homes; every other skill, agent or
# command file holds it at most once (one line that links to the home). SKILL.md, loaded on
# every coordinator call, stays within 12,000 characters.
python3 -I - "$plugin" <<'PY5' && ok "one home per rule: key phrases only in their homes (others at most once)" || bad "a rule's key phrase is copied outside its homes"
import os, re, sys
p = sys.argv[1]; sk = "skills/coordinator/references/"
rules = {  # name: (regex, homes)
    "same-session Next": (r"(?<!build #<n> )\(same\s+session\)", [sk + "procedures/review-merge.md", sk + "templates/unit-brief.md"]),
    "merge notice": (r"merged\.\s+Next:", [sk + "procedures/review-merge.md", sk + "templates/unit-brief.md"]),
    "detach": (r"detach_session", [sk + "sessions.md"]),
    "top level": (r"top[\s-]+level", [sk + "sessions.md"]),
    "archive procedure": (r"archive_session", [sk + "sessions.md"]),
    "archive alone": (r"alone\s+in\s+its\s+own\s+message", [sk + "sessions.md"]),
    "card cannot carry a folder": (r"card\s+cannot\s+carry", [sk + "sessions.md"]),
    "app start cap": (r"without\s+a\s+card", [sk + "sessions.md"]),
    "PR ready on push": (r"(?i)never\s+wait(s|ing)?\s+for\s+CI", [sk + "templates/unit-brief.md", sk + "procedures/review-merge.md"]),
    "delegation split": (r"self-contained\s+one-round\s+work", [sk + "sessions.md"]),
    "needs a session": (r"blocked:\s+needs\s+a\s+session", [sk + "sessions.md", "agents/oneoff-builder.md"]),
}
files = []
for d in ("skills", "agents", "commands"):
    for dp, _, fs in os.walk(os.path.join(p, d)):
        files += [os.path.relpath(os.path.join(dp, f), p) for f in fs if f.endswith(".md")]
errs = []
for name, (rx, homes) in rules.items():
    for h in homes:
        if not re.search(rx, open(os.path.join(p, h)).read()):
            errs.append(f"{name}: missing from its home {h}")
    for f in files:
        if f in homes: continue
        n = len(re.findall(rx, open(os.path.join(p, f)).read()))
        if n > 1: errs.append(f"{name}: {n}x in {f}")
for e in errs: print("  " + e)
sys.exit(1 if errs else 0)
PY5
# Delegation split (#63): one home in sessions.md (subagent vs session, override, too-large stop,
# fix rounds, both runtimes); the profile, its template, milestone-start, review-merge and the
# builder link to it; the profile may override it per unit.
ss=references/sessions.md
has $ss 'Subagent or session (delegation split)' && has $ss '150k' && has $ss 'Draft: required' \
  && has $ss 'Override per unit' && has $ss 'agent id' && has $ss '`runtimes.md`' \
  && ok "sessions.md is the home of the delegation split" || bad "sessions.md lacks the delegation split"
for f in references/profile.md references/templates/PROFILE.md references/procedures/milestone-start.md \
         references/procedures/review-merge.md ../../agents/oneoff-builder.md; do
  has "$f" 'references/sessions.md' && has "$f" 'delegation split\|Delegation:' \
    && ok "$f links to the delegation split" || bad "$f does not link to the delegation split"
done
has references/profile.md 'Delegation: <unit>' && has references/templates/PROFILE.md '- Delegation:' \
  && ok "profile: per-unit Delegation override" || bad "profile lacks the per-unit Delegation override"
has references/procedures/review-merge.md 'findings only' && has ../../agents/oneoff-builder.md 'findings only' \
  && ok "fix rounds on a subagent PR: resume, else fresh builder with PR + findings" || bad "subagent fix rounds missing"
has references/runtimes.md 'invoke_subagent' && has references/runtimes.md 'swarm(action="add"' && has references/runtimes.md 'split: `sessions.md`' \
  && ok "runtimes.md maps the split for both runtimes" || bad "runtimes.md lacks the split map"
# Staffing caps (#53): one home in sessions.md (5 working, 10 starts per owner message, the rest
# to Pending starts, another repo only user_asked, Antigravity no cap); linked from SKILL item 5
# and milestone-start; the template's Pending starts names the caps; audit reports old lines.
has $ss '## Staffing caps' && has $ss 'at most 5 working at once and at most 10 starts per owner message' \
  && has $ss 'Pending starts' && has $ss 'next owner turn' && has $ss 'initiation: "user_asked"' \
  && has $ss 'never proposed as a card' && has $ss 'Antigravity:\*\* no cap' \
  && ok "sessions.md is the home of the staffing caps" || bad "sessions.md lacks the staffing caps (5 / 10 / Pending starts / user_asked / Antigravity)"
has SKILL.md 'starting sessions.*caps: `sessions.md`' && ok "SKILL item 5 links the staffing caps" || bad "SKILL item 5 lacks the caps link"
has references/procedures/milestone-start.md 'Staffing caps' && has references/procedures/milestone-start.md '5 agents' \
  && has references/procedures/milestone-start.md '10 starts per owner message' && has references/procedures/milestone-start.md 'Pending' \
  && ok "milestone-start staffs within the caps" || bad "milestone-start lacks the staffing caps"
has references/templates/COORDINATION.md 'staffing caps' && has references/templates/COORDINATION.md '<added YYYY-MM-DD>' \
  && ok "COORDINATION template: Pending starts names the caps, dated lines" || bad "COORDINATION template Pending starts lacks the caps / date"
has ../../scripts/audit-check.sh 'Pending starts' && has ../../scripts/audit-check.sh 'latest owner turn' \
  && ok "audit reports pending starts older than one owner turn" || bad "audit lacks the pending-starts check"
# Archive alone (#52): archive_session goes alone in its own message (one home sessions.md);
# SKILL, review-merge step 6 and pitfalls say it once; Antigravity keeps swarm kill.
for f in references/sessions.md references/pitfalls.md; do
  has "$f" 'alone in its own message' && ok "$f: archive_session alone in its own message" \
    || bad "$f does not send archive_session alone in its own message"
done
has references/sessions.md 'never in parallel' && has references/runtimes.md 'swarm(action="kill"' \
  && ok "archive alone: never in parallel; Antigravity swarm kill kept" || bad "archive alone lacks never-in-parallel or swarm kill"
# No project decision ids in kit text (#51): an id like C-015 means another rule in another
# ledger. Skill (except templates/), agents, commands, hooks and check-context.sh say the rule or
# its reason instead; ledger-lint.sh's C-123 is its documented example, CHANGELOG.md
# keeps its history.
ids=$(cd "$plugin" && grep -rnE 'C-[0-9]{3}' skills agents commands hooks scripts/check-context.sh 2>/dev/null \
  | grep -v '^skills/coordinator/references/templates/' || true)
[ -z "$ids" ] && ok "kit text cites no project decision id (C-0xx)" \
  || { bad "kit text cites a project decision id"; echo "$ids" | sed 's/^/  /'; }
# Tiers (#94): the kit names no model. Only full format ids in quotes (claude-x-n) inside scripts
# are allowed: they are a runtime's transcript format (process-report.py prices).
names=$(cd "$root" && python3 -I - <<'PY5'
import os, re
bad = re.compile(r"(?<![a-z])(opus|sonnet|haiku|fable|mythos)(?![a-z])|(?<![a-z])claude-[0-9]|(?<![a-z])(gemini|gpt)[ -]([0-9]|pro|flash|oss)", re.I)
files = ["README.md", "CHANGELOG.md"]
for d, _, fs in os.walk("plugins"):
    files += [os.path.join(d, f) for f in fs if not f.endswith(".pyc")]
for f in sorted(files):
    for n, line in enumerate(open(f, encoding="utf-8"), 1):
        if "/scripts/" in f:
            line = re.sub(r'"claude-[a-z0-9.-]+"', '""', line)
        if bad.search(line):
            print(f"{f}:{n}: {line.strip()[:100]}")
PY5
) && [ -z "$names" ] && ok "kit names no model" || { bad "kit names a model (use a tier: light, standard, strong)"; echo "$names" | sed 's/^/  /'; }
has references/roles.md '## Model and effort' && has references/roles.md 'Run: <tier>/<effort>, <reason>' \
  && has references/roles.md 'one tier or effort higher' && has references/roles.md 'set_session_effort' \
  && has references/roles.md 'use the nearest and record it' && has references/roles.md 'never how much of the plan' \
  && ok "roles.md: tiers, effort, escalation, the way effort takes effect" || bad "roles.md lacks part of Model and effort"
has references/templates/task-issue.md 'Run: <light | standard | strong>/<effort>, <reason>' \
  && ok "issue template has the Run line" || bad "issue template lacks the Run line"
for f in references/procedures/ticket.md references/procedures/milestone-start.md references/procedures/review-merge.md references/token-economy.md; do
  has "$f" '"Model and effort"' && ok "$f points at Model and effort" || bad "$f does not point at Model and effort"
done
has references/templates/PROFILE.md 'Run limits: none\.' && ! has references/templates/PROFILE.md '<model>' \
  && ok "PROFILE template: run limits, no model column" || bad "PROFILE template lacks run limits or still has a model cell"
has references/profile.md 'stay valid as that project' \
  && ok "profile.md keeps older model cells valid as limits" || bad "profile.md drops older model limits"
# Spec for a risk area (#113): the template's section, the one place that says when (the profile's
# section 6 only), approval before the start, the Reviewer's spec mode, the PR size target.
has references/templates/task-issue.md '## Spec (only in a risk area of PROFILE section 6; omit elsewhere) Risk area: ' \
  && has references/templates/task-issue.md '- Invariants: .* - Split: .* - Way back: .* - Tests: .* ## Depends on' \
  && ok "issue template: the Spec section, risk areas only" || bad "issue template lacks the Spec section or a part of it"
has references/procedures/ticket.md '## Spec for a risk area Only for an issue that touches a risk area the profile lists in section 6' \
  && has references/procedures/ticket.md 'There is no other list' && has references/procedures/ticket.md 'Any other issue skips this section' \
  && has references/procedures/ticket.md 'only with the comment `Spec approved: <date>`' \
  && ok "ticket: spec for section 6 areas only, handed out only when approved" || bad "ticket lacks part of the spec rule"
python3 -I - "$skill/references/procedures/milestone-start.md" <<'PY' && ok "milestone-start: specs approved before the staffing step" || bad "milestone-start lacks the spec approval before staffing"
import sys
t = " ".join(open(sys.argv[1], encoding="utf-8").read().split())
a, b = t.index("**Specs.** For each issue with a Spec section, before anyone is started on it ("), t.index("4. **Staff it now")
for x in ('"spec review"', "`Spec approved: <date>`", "`CHANGES REQUIRED`", "`BLOCK`", '"Pending starts"', "does not replace the Reviewer on the PR"):
    assert a < t.index(x, a) < b, x
PY
rv="../../agents/reviewer.md"
has "$rv" 'Told "spec review": follow "Spec review" below' && has "$rv" '## Spec review' \
  && has "$rv" 'Verdict (spec #<issue>): APPROVE | CHANGES REQUIRED | BLOCK' && has "$rv" 'Verdict: APPROVE | CHANGES REQUIRED | BLOCK' \
  && has "$rv" 'Invariants without a test:' && ok "reviewer: spec review input and verdict" || bad "reviewer lacks the spec review"
has references/review-checklist.md 'the target is 400 hand-written lines' && has references/review-checklist.md 'says why it was not split' \
  && has references/review-checklist.md 'a reason does not replace the split' && has references/review-checklist.md '## Spec (a risk area only)' \
  && ok "checklist: PR size target and the spec" || bad "checklist lacks the PR size target or the spec"
# Live proof (#114): the template's line with what counts in two lines, the rule's one home in
# ticket.md, the paid run, the Reviewer's check, `waiting` as a debt row with the ROADMAP's columns.
python3 -I - "$skill/references" <<'PY' && ok "live proof: template, ticket, checklist and review-merge agree" || bad "live proof: a part is missing (see above)"
import os, re, sys
def part(f, start, end=None):
    t = open(os.path.join(sys.argv[1], f), encoding="utf-8").read()
    t = t[t.index(start):]
    return t if end is None or end not in t[1:] else t[:t.index(end, 1)]
def need(where, t, *words):
    t = " ".join(t.split())
    for w in words: assert w in t, f"{where}: {w}"
form = part("templates/task-issue.md", "```markdown", "\n```\n")
lines = form[form.index("\nLive proof: <PR | waiting>, <the run that proves it>") + 1:].split("\n")
assert "only built on an outside integration; omit elsewhere" in lines[0], "template: who has the line"
assert lines[1].startswith("Counts: ") and lines[2].startswith("Does not count: ") and not lines[3], "template: proof in two lines"
need("template", lines[1], "real service, device or program", "date, commit, call, what came back", "no secrets")
need("template", lines[2], "a mock", "a recorded answer")
assert form.index("\nRun: ") < form.index("\nLive proof: ") < form.index("\n## Spec"), "template: place of the line"
need("writer", part("templates/task-issue.md", "Rules for the writer"), '"Live proof")', "A paid run adds its price")
steps = part("procedures/ticket.md", "## Steps", "\n## ")
need("ticket step 2", steps[steps.index("\n2. "):steps.index("\n3. ")], 'the `Live proof:` line ("Live proof" below)')
sec = part("procedures/ticket.md", "## Live proof\n", "\n## ")
need("ticket", sec, "Any other issue skips this section", "`PR`: the agent can make the run before the merge",
     "the run needs the owner, money, a device or a deploy", "names **one** smallest run and its price",
     "owner queue", "`Live proof approved: <date>, <run>, <price>`", "Nobody makes the run before that comment",
     "a second run is asked again", "no real customer and no production data", "never part of the test suite or CI")
need("checklist", part("review-checklist.md", "## Live proof", "\n## "), "The issue has the `Live proof:` line",
     "A mock or a claim in its place is a finding", "is older than the run", "`UNVERIFIED: <the run>`")
rm = part("procedures/review-merge.md", "**Live proof**", "\n6. ")
need("review-merge", rm, "no line in the issue → set it now", "otherwise send it back", "`waiting` → it may merge",
     "Never make the run yourself")
head = re.search(r"^\| What \|.*$", part("templates/ROADMAP.md", "## Verification debt"), re.M).group(0)
for col in [c.strip() for c in head.strip("|").split("|")]:
    assert re.search(r"\b" + col + r"\b", rm[rm.index("in the same turn:"):]), f"review-merge: debt column {col}"
PY
# Docs-only PRs (#171): heavy jobs skip, docs that are read stay in the paths, one check passes.
has references/templates/platform-brief.md 'only `\*\.md` or `docs/\*\*` skips heavy test jobs' \
  && has references/templates/platform-brief.md "tests or the app read stays in that job's paths" \
  && has references/templates/platform-brief.md 'at least one passing check' \
  && ok "platform-brief: docs-only PRs skip heavy jobs, one check still passes" \
  || bad "platform-brief lacks the docs-only CI rule"
# Packs before "PR ready" (#115): the brief names the packs and runs their lists in rule 4, every
# pack has the section the rule names, and the lists and the Reviewer's two checks have one home.
python3 -I - "$plugin" <<'PY' && ok "packs: brief, lists, checklist and Reviewer agree" || bad "packs: a part is missing (see above)"
import glob, os, re, sys
p = sys.argv[1]; ref = os.path.join(p, "skills/coordinator/references")
def read(f): return open(os.path.join(ref, f), encoding="utf-8").read()
def need(where, t, *words):
    t = " ".join(t.split())
    for w in words: assert w in t, f"{where}: {w}"
def cut(t, start, end): return t[t.index(start):].split(end)[0]
brief = read("templates/unit-brief.md")
need("brief line", cut(brief, "\nPacks: <", "\n\n"), "profile section 6", "absolute path", "`none`")
rule4 = cut(brief, "\n4. Gate:", "\n5. ")
need("rule 4", cut(rule4, "\n   Packs: ", "\n5. "), "before that report", '"Checklist" of each pack on the Packs line',
     "fix what fails", "`Pack check: <pack>:", "UNVERIFIED: <items you could not check", "After fixes, again for what they touch")
packs = sorted(glob.glob(os.path.join(ref, "packs/*.md")))
assert packs, "no packs"
lists = {}
for f in packs:
    n = os.path.basename(f); t = read("packs/" + n)
    assert len(re.findall(r"^## Checklist \(adds to the core checklist\)$", t, re.M)) == 1, f"{n}: one Checklist section"
    lists[n] = cut(t, "## Checklist (", "\n## ")
ui, saas = lists["ui-product.md"], lists["saas-multitenant.md"]
need("ui-product", ui, "Focus and keyboard", "without a mouse", "always visible", "Escape closes it", "focus returns to what opened it",
     "Focus is not lost", "an input method composes", "Every control has a name", "focus goes to the first wrong field")
need("saas-multitenant", saas, "**Migrations:**", "old and the new code both run", "runs in batches", "**Locks:**",
     "without blocking writes", "lock timeout", "No network call inside a transaction", "**Data exposure:**",
     "never the whole record", "its tenant policy from its first migration", "as another tenant and as a lower role")
check = read("review-checklist.md")
need("checklist", cut(check, "## Evidence", "\n## "), "author's `Pack check:` line", "`templates/unit-brief.md` rule 4",
     "go through the pack's list yourself", 'say so under "Unverified", no finding by itself')
need("checklist", cut(check, "## Correctness", "\n## "), "The tests would catch the bug", "fails on the old code",
     "No error is swallowed silently", "who learns that it failed", "says why in the code")
need("reviewer", open(os.path.join(p, "agents/reviewer.md"), encoding="utf-8").read(), "errors swallowed silently",
     "tests that would not catch the bug", '(checklist, "Correctness")')
homes = {r"Pack\s+check:": ["templates/unit-brief.md", "review-checklist.md"], r"who\s+learns\s+that": ["review-checklist.md"],
         r"fails\s+on\s+the\s+old\s+code": ["review-checklist.md"], r"without\s+a\s+mouse": ["packs/ui-product.md"],
         r"Data\s+exposure": ["packs/saas-multitenant.md"]}
for dp, _, fs in os.walk(p):
    for f in fs:
        if not f.endswith(".md"): continue
        rel = os.path.relpath(os.path.join(dp, f), ref)
        t = open(os.path.join(dp, f), encoding="utf-8").read()
        for rx, hs in homes.items(): assert rel in hs or not re.search(rx, t), f"{rx} is copied into {rel}"
PY
# The profile holds choices only (#146): the template says kit defaults apply and copies none.
has references/templates/PROFILE.md 'Kit defaults apply' \
  && ! has references/templates/PROFILE.md '250k\|PR #<n> merged\|Context: <k tokens>\|ci-watch\|costs money\|every new head' \
  && ok "PROFILE template: choices only, kit defaults apply" || bad "PROFILE template copies kit defaults or does not say they apply"
# Owner merges (#58): the Flow line defaults to none; profile.md explains it; SKILL item 6 limits
# owner merge asks to that line; audit flags the asks the profile does not back.
has references/templates/PROFILE.md '- Owner approves merges into: none\. ' \
  && ok "PROFILE template: Owner approves merges into: none" || bad "PROFILE template lacks 'Owner approves merges into: none.'"
has references/profile.md 'Owner approves merges into: none | <branch>' \
  && ok "profile.md explains owner merges" || bad "profile.md lacks owner merges"
has SKILL.md "Owner approves merges into:\` names (default none)" \
  && ok "SKILL: owner merges only where the profile names the branch" || bad "SKILL lacks the owner-merge line"
has references/procedures/audit.md 'Owner merge asks:\*\*' && has references/procedures/audit.md 'does not name' \
  && ok "audit flags owner merge asks the profile does not back" || bad "audit lacks the owner merge asks check"
# Runtime parity (#55): SKILL lists what Antigravity does not enforce and where its release
# install comes from; README documents that install. (The two manifest versions: the
# "the two plugin.json files agree" check above.)
rt=references/runtimes.md
has $rt 'Silent: the merge reminder and the Next-sent note' && has $rt 'No builder exemption in the edit guard' \
  && has $rt 'no merge let-through in the rotation guard' && has $rt '`UNVERIFIED` whether PreInvocation hooks run' \
  && has $rt 'scripts/ag-install.sh' && has SKILL.md '`references/runtimes.md`' \
  && ok "runtimes.md lists what Antigravity does not enforce; SKILL points to it" || bad "runtimes.md lacks the Antigravity differences or SKILL does not point to it"
grep -q 'ag-install.sh --check' "$root/README.md" && grep -q 'release tag' "$root/README.md" \
  && ok "README documents the Antigravity release install" || bad "README lacks the Antigravity release install"
# Kit upgrade path (#54): every changelog entry newer than 0.10.0 (the audit's kit check starts there) has an Upgrade list; the
# kit line of the SessionStart hook, the audit's kit check and the release message are where it is used.
missing="$(python3 -I - "$root/CHANGELOG.md" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
text = re.split(r"^- \*\*0\.10\.0\*\*", text, maxsplit=1, flags=re.M)[0]
for e in re.split(r"^- ", text, flags=re.M)[1:]:
    if "**Upgrade" not in e:
        print(" ".join(e.split())[:70])
PY
)"
[[ -z "$missing" ]] && ok "every changelog entry since 0.11.0 has an Upgrade list" || bad "changelog entries since 0.11.0 without **Upgrade**: $missing"
grep -q kit_line "$plugin/hooks/session-start.sh" && grep -q kit_notice "$plugin/hooks/kit-notice.sh" && grep -q 'Kit upgrade' "$skill/references/procedures/audit.md" \
  && grep -q 'Coordinator kit unit only' "$skill/references/procedures/milestone-close.md" \
  && ok "kit version notice, audit step and release message are wired" || bad "kit upgrade path incomplete (session-start kit_line, audit 'Kit upgrade', milestone-close kit step)"
# One shared marketplace (#127): the release step bumps the semi-plugins entry; nothing in the
# plugin, nor README's install, names the old marketplace or repo (CHANGELOG.md and its
# upgrade steps may).
has references/procedures/milestone-close.md 'hoanghuynh296/semi-plugins' && has references/procedures/milestone-close.md 'marketplace update semi' \
  && [[ -z "$(grep -rnE 'coordinator-marketplace|semi-marketplace|hoanghuynh296/claude-coordinator([^-]|$)' "$skill" "$plugin/hooks" "$plugin/scripts" "$plugin/plugin.json" "$plugin/.claude-plugin" \
       | grep -vE '^[^:]*/scripts/agent-tools\.json:[0-9]+: *"pluginsOff": \["semi-design@semi-marketplace", "design-system@semi", "ui-kit@semi"\]$' \
       | grep -vE '^[^:]*/scripts/ag-install\.sh:[0-9]+: *case "\$r" in \*/hoanghuynh296/claude-coordinator\|')" ]] \
  && sed -n '/^## Install/,/^## For the owner/p' "$root/README.md" | grep -q 'install coordinator@semi' \
  && ! sed -n '/^## Install/,/^## For the owner/p' "$root/README.md" | grep -q 'install coordinator@coordinator-marketplace' \
  && ok "shared marketplace: release step, no old names in the plugin or the install text" || bad "shared marketplace: release step or names (#127)"
python3 -I - "$root/CHANGELOG.md" <<'PY' && ok "the 0.15.1 upgrade list is complete and in order" || bad "the 0.15.1 upgrade list lacks a step or is out of order (#127)"
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
part = text.split("**Upgrade to 0.15.1", 1)[1].split("\n- ", 1)[0]
flat = " ".join(part.split())
assert "is public and holds the `coordinator` entry" in flat, "precondition"
steps = [" ".join(x.split()) for x in re.split(r"^    \d\. ", part, flags=re.M)[1:]]
def at(needle):
    hits = [i for i, x in enumerate(steps) if needle in x]
    assert hits, needle
    return hits[0]
close = at("Close every coordinator and agent session")
add = at("marketplace add hoanghuynh296/semi-plugins")
inst = at("plugin install coordinator@semi")
uninst = at("plugin uninstall coordinator@coordinator-marketplace")
remove = at("marketplace remove coordinator-marketplace")
ag = at("ag-install.sh --check")
assert close < add < inst < uninst < remove, (close, add, inst, uninst, remove)
assert "hook runs twice" in steps[close] and "plugin root" in steps[close], "why sessions are closed"
assert ag > remove and "Start the sessions again" in steps[-1]
PY
# Lean tools rollout (#56): defaults per unit kind in profile.md, a Tools column in the template,
# the audit flag, the agent's report, and one ordered upgrade list that names every needed step.
tpl="$skill/references/templates/PROFILE.md"
has references/profile.md '| API, docs, CLI | `none` |' && has references/profile.md '| web UI | `browser semi-design` |' \
  && has references/profile.md '| iOS app | `ios-simulator` |' && has references/profile.md 'deploys to Cloudflare (any kind) | .*`cloudflare`' \
  && ok "profile.md: default tool groups per unit kind" || bad "profile.md lacks the default tool groups"
python3 -I - "$tpl" <<'PY' && ok "PROFILE template: Tools column" || bad "PROFILE template lacks the Tools column"
import sys
t = open(sys.argv[1], encoding="utf-8").read()
rows = t[t.index("| Unit | Repo / path |"):].split("\n")[:3]
assert len({r.count("|") for r in rows}) == 1 and "| Tools |" in rows[0]
PY
has ../../scripts/audit-check.sh 'cat-file' && has ../../scripts/audit-check.sh 'no lean tools' \
  && has ../../scripts/audit-check.sh 'Upgrade to 0.14.0..\{0,3\} step 6' \
  && has references/templates/unit-brief.md 'blocked: need tool <group>' \
  && ok "audit flags a unit without the lock; the brief reports a missing tool" || bad "audit lean-tools flag or brief report missing"
python3 -I - "$root/CHANGELOG.md" <<'PY' && ok "the 0.14.0 upgrade list is complete and in order" || bad "the 0.14.0 upgrade list lacks a step or is out of order"
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
part = text.split("**Upgrade to 0.14.0", 1)[1].split("\n- ", 1)[0]
steps = re.split(r"^  (\d)\. ", part, flags=re.M)
assert steps[1::2] == [str(i) for i in range(1, 9)], steps[1::2]
need = [("ag-install.sh --check", "all unit dirs", "--no-guard"),
        ('"Integration limit" to "Release"', "Antigravity:", "`Tools` column", "Owner approves merges into:", "DECISIONS.md"),
        ("#### Group", "Integration ahead by", "Pending starts"),
        ("install-guards.sh <ledger-dir>",),
        ('install-guards.sh --agent "<project>" <unit>', "Your coordinator is the session"),
        ('install-guards.sh --tools "<groups>" <worktree>', "--adopt-existing", "lean-tools.lock.json"),
        ("need tool <group>",),
        ("step 13", "step 14", "step 15", "Kit: 0.14.0")]
for body, words in zip(steps[2::2], need):
    flat = " ".join(body.split())
    for x in words:
        assert x in flat, x
# every issue whose entry has real upgrade steps is in the list
for i in ("#10", "#38", "#50", "#53", "#54", "#56", "#57", "#58", "#59", "#64", "#84", "#85"):
    assert re.search(re.escape(i) + r"\b", part), i
PY
# Challenge before the plan (#112): the idea is heard, argued against and asked about with cards
# before step 2 drafts anything; "do not build" stops; the PLAN keeps the two checked titles.
python3 -I - "$skill/references/procedures" <<'PY6' && ok "kickoff, adopt and ticket challenge an idea first (#112)" || bad "the challenge rules (#112) are incomplete"
import os, re, sys
def text(n):
    return " ".join(open(os.path.join(sys.argv[1], n), encoding="utf-8").read().split())
def need(where, body, *words):
    for w in words:
        assert w in body, f"{where}: {w}"
k, a, t = text("kickoff.md"), text("adopt.md"), text("ticket.md")
s1, rest = k[k.index("## Step 1"):].split("## Step 2", 1)
s2, rest = rest.split("## Step 3", 1)
s4 = rest.split("## Step 4", 1)[1].split("## Step 5", 1)[0]
hear, b = s1.split("### 1b.", 1)
b, c = b.split("### 1c.", 1)
need("1a", hear, "no objection, no proposal, no question list", "one open question")
brief = b.split("```text", 1)[1].split("```", 1)[0]
need("1b", b, "Before any plan exists", "fresh subagent", "not your opinion", "`not independent`")
need("brief", brief, "Five angles, at most two points each", "check whether you can search the web",
     '"not searched"', "riskiest assumption", "cheapest way to test it", "an opposite direction",
     "a smaller direction", "do not build")
assert re.findall(r" ([1-9])\. [A-Z]", brief) == list("12345"), "five angles"
need("1c", c, "one main round", "AskUserQuestion", "First user", "Scope of the first stretch", "Measure",
     "as told, the smaller one, the opposite one, do not build", "At most one question of a round is open",
     "second round", "No third round", "a group or company handbook", "Budget, releaser", "one at a time",
     "No ledger, repo, label, issue or registration is created")
need("step 2", s2, "`## Objections`", "`## Rejected options`", "`not searched`", "a `<...>` left from a draft")
need("step 4", s4, '--owner <github-user> --plan <PLAN.md>`')
assert "Ask the owner these questions together" not in k, "the old interview is back"
need("adopt", a, "`kickoff.md` steps 1a to 1c", '"Objections" and "Rejected options"', "plan-check.sh", "an opposite one",
     '"Do not build" stops that work')
need("ticket", t, "new **large** group; never for a small or urgent issue", "**one** point per angle", "owner queue",
     '"Objections" and "Rejected options"')
assert t.index("short challenge first") < t.index("1. From `coordination/PROFILE.md`"), "ticket: challenge before the steps"
PY6
# Lean kit text (#144): each rule is said in its home and pointed to elsewhere; every file the
# workflow index names exists; pitfalls.md is history no step asks to read; each pack opens with
# its checklist; and every skill, agent and command file stays within its character budget.
python3 -I - "$plugin" <<'PY' && ok "lean text: homes, pointers, history, packs, size budgets" || bad "lean text (#144): see above"
import glob, os, re, sys
p = sys.argv[1]; sk = "skills/coordinator/"; ref = sk + "references/"
def read(f): return open(os.path.join(p, f), encoding="utf-8").read()
def flat(f): return " ".join(read(f).split())
errs = []
md = sorted(os.path.relpath(f, p) for d in ("skills", "agents", "commands")
            for f in glob.glob(os.path.join(p, d, "**", "*.md"), recursive=True))
# Said in its home (all of them); anywhere else only as one pointer in a file allowed below.
homes = {
    r"short\s+and\s+complete,\s+with\s+nothing\s+redundant": [ref + "principles.md", ref + "templates/unit-brief.md", "agents/oneoff-builder.md"],
    r"Silent:\s+the\s+merge\s+reminder": [ref + "runtimes.md"],
    r"next\s+owner\s+desktop\s+turn": [ref + "sessions.md"],
    r"at\s+most\s+5\s+working\s+at\s+once": [ref + "sessions.md"],
    r"Archive\s+finished\s+sessions": [ref + "sessions.md"],
    r"(?i)same-session\s+cap": [ref + "procedures/review-merge.md", ref + "profile.md"],
}
pointers = {  # the pointers allowed today, each at most once
    r"next\s+owner\s+desktop\s+turn": [ref + "procedures/coordinator-register.md", ref + "procedures/audit.md"],
    r"Archive\s+finished\s+sessions": [ref + "procedures/audit.md", ref + "pitfalls.md"],
}
for rx, hs in homes.items():
    for h in hs:
        if not re.search(rx, read(h)): errs.append(f"{rx}: missing from its home {h}")
    for f in md:
        if f in hs: continue
        n = len(re.findall(rx, read(f)))
        if n > (1 if f in pointers.get(rx, []) else 0): errs.append(f"{rx}: {n}x in {f}, not a home or an allowed pointer")
# Pointed to: the skill points at the homes it no longer repeats; every file the index names exists.
for w in ("`references/sessions.md`", "`references/runtimes.md`", "`references/workflow.md`"):
    if w not in flat(sk + "SKILL.md"): errs.append(f"SKILL.md does not point to {w}")
for n in re.findall(r"`([a-z/-]+\.md)`", read(ref + "workflow.md")):
    if not os.path.isfile(os.path.join(p, ref, n)): errs.append(f"workflow.md names a missing {n}")
# pitfalls.md is history: no other file asks to read it.
for f in md:
    if f != ref + "pitfalls.md" and re.search(r"(?i)read\b[^\n]{0,40}pitfalls|pitfalls\.md`? \(read", read(f)):
        errs.append(f"{f} asks to read pitfalls.md")
if "History, not a procedure" not in read(ref + "pitfalls.md"): errs.append("pitfalls.md does not say it is history")
# Each pack puts its checklist first.
for f in md:
    if f.startswith(ref + "packs/"):
        first = re.search(r"^## (.*)$", read(f), re.M)
        if not first or not first.group(1).startswith("Checklist"): errs.append(f"{f}: the checklist is not first")
# Command files stay thin wrappers (kept: each is a slash entry the owner may type, loaded only
# when typed); every reference, agent and the skill has a character budget.
budget = {sk + "SKILL.md": 7700, ref + "workflow.md": 2500, ref + "sessions.md": 9200,
          ref + "procedures/review-merge.md": 9600, ref + "state-files.md": 9000,
          ref + "pitfalls.md": 12500, ref + "profile.md": 16000}
for f in md:
    cap = budget.get(f, 600 if f.startswith("commands/") else 5000 if f.startswith("agents/") else 10000)
    n = len(read(f))
    if n > cap: errs.append(f"{f} is {n} characters, over its budget {cap}")
for e in errs: print("  " + e)
sys.exit(1 if errs else 0)
PY
echo "passed $pass, failed $failn"
[[ $failn -eq 0 ]]
