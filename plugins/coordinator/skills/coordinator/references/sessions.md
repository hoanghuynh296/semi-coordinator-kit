# Sessions and messages

The one home for how sessions are started, placed, named, messaged, rotated and archived, and
when a task goes to a subagent (delegation split). The same-session next issue and the merge
notice: `procedures/review-merge.md` step 9 (coordinator), `templates/unit-brief.md` rule 11 (agent).

## Placement and names

- **All sessions are top-level peers**, each in its own worktree (one sharing a worktree
  cannot be detached): a nested chain grows on every rotation and is archived with its parent. Nested: `mcp__ccd_session_mgmt__get_session` shows a
  `parentSessionId` and no `detached: true`. The starter detaches it at once
  (`mcp__ccd_session_mgmt__detach_session`); failing that it detaches itself (`self`); refused
  too: ask the owner to drag it out.
- A replacement is never started by the session it replaces: an agent's by the coordinator, a
  coordinator's by the old coordinator (then detached) or by the owner from the sidebar.
- A name belongs to one live session: before a replacement takes it, rename the old one
  "<name> (old)" or archive it. Names: "Coordinator: <project>" (set at registration,
  `procedures/coordinator-register.md`), "Agent: <unit>", per-issue "Agent: <unit> #<issue>".
  Sessions are found by name, never by id; ids stay out of the ledger. A new coordinator sends
  every live agent one message with its name.
- `per-issue` units get a fresh session per issue, except under the same-session rule.

## Archiving

- The app setting `auto_archive_on_pr_close` (archive a session when a PR it touched closes)
  stays off (`coordinator-register.md`). The coordinator archives a `per-issue` agent after
  merging its PR; a `standing` session is archived only when it is replaced. While the setting
  is still on: after each merge, `mcp__ccd_pr__get_status` and `mcp__ccd_pr__unbind_pr`.
- **Calls that reach outside the session** (archive; a push or a message whenever the app's hook
  rewrites its input) go alone in its own message, never in parallel with other calls: the
  rewrite voids auto mode's verdict on every call sent with it.
- **Archive procedure** (wherever this kit says "archive"): `mcp__ccd_session_mgmt__archive_session`
  alone in its own message; refused with a rewritten input → once more with exactly that input;
  still refused → rename it "<name> (old)" (`set_session_title`) and add it to ONE owner-queue
  line "Archive finished sessions: <names>" (`audit` checks it). Never message an archived
  session. Antigravity: `swarm(action="kill")`.

## Messages

- No ack or status pings. An agent is working on its issue or waiting on the coordinator
  (`templates/unit-brief.md` rule 11).
- One batched message per agent per round, both ways: every message wakes the receiver, which
  re-reads its whole context. At once only `PR ready:`, `Draft ready:`, `new work:` (the owner
  is waiting on it), "blocked" and a handover; anything else rides in the next of those.
- Agents report every outcome by message to "Coordinator: <project>" (no turn-end note reaches
  a peer), ending `Context: <k tokens>`, within the profile's length. To the owner: short,
  decisions first.
- Agents do their own git plumbing. Never subscribe to idle notices.

## Subagent or session (delegation split)

The coordinator follows this default, not a case-by-case pick. Both cost about the same per
task (measured 2026-11: 5.4M tokens per subagent task, 5.3M per session PR); sessions add start
and archive friction, subagents cannot be steered by the owner and end with the coordinator.

- **Subagent:** self-contained one-round work (docs, fixtures, investigations, audits, version
  bumps, codemods, small fixes) outside every Reviewer-mandatory risk area (profile section 6),
  expected under about 150k context; and any brief while sessions cannot be started.
- **Session:** product features, risk-area work, `Draft: required` UI work, work likely to need
  review rounds or to outlast the coordinator's session.
- **Override per unit:** one profile line (Session column or Budgets: `Delegation: <unit>:
  sessions only` / `subagent for <kinds>`) wins over this default.
- **Too large for a subagent** (a risk area, over about 150k, a design decision, several
  rounds): the builder pushes what it has, opens or updates its PR and reports `blocked: needs a
  session` with the link; the coordinator starts a session with that PR link in its prompt (same branch).
- **Unfinished builder** (partial, or no PR link and head SHA): resume it; no review or merge.
- **Fix rounds on a subagent PR:** resume the same subagent with the findings (`SendMessage` to
  its agent id; Antigravity `send_message`); gone → a fresh `oneoff-builder` with the PR link
  and the findings only.
- Same briefs and contracts either way; the tools per runtime: `runtimes.md`.

### An agent's own subagent

- An agent may give a self-contained piece of its **current issue** to a general-purpose
  subagent: one at a time, in the foreground (`run_in_background: false`), in the agent's own
  worktree and branch while the agent waits.
- The subagent never commits, pushes, opens a PR or messages anyone (so never
  `oneoff-builder`, which does). Its brief carries the owner's requests verbatim, the decisions
  already taken, the files and these limits.
- Afterwards the agent reads the diff, runs the local gate and commits.
- An agent never runs a subagent in the background and never starts a session. A large or
  design-changing request goes to rotation, not to a subagent.

## Staffing caps

- **Claude Code:** the app starts at most 10 sessions without a card per owner message and
  refuses a 6th working agent. Start most urgent first, at most 5 working at once and at most 10
  starts per owner message; each one over gets a line under "Pending starts" (`COORDINATION.md`)
  and starts first on the next owner turn. Subagents do not count.
- **Another repository** (folder, host, environment or preset differs from the coordinator's):
  started only in an owner-started turn (`initiation: "user_asked"` with its `cwd`), never
  proposed as a card: a card cannot carry a host, folder, environment or preset. Else it waits
  under "Pending starts".
- **Antigravity:** no cap; `swarm` starts every agent the stretch needs.

## When sessions cannot be started

- Sessions start only in an owner turn from the desktop app: start all the stretch needs then.
- Otherwise (Remote Control, a terminal CLI coordinator, no tool) every brief runs as a
  background `oneoff-builder` in `<unit>/.claude/worktrees/builder-<name>`; session-side ones
  move to sessions at the next desktop turn. The edit guard lets a builder write in its own
  worktree; on Antigravity, or on a guard refusal there, re-register with `--no-guard`
  (`coordinator-register.md`) for that time only. The coordinator still edits no unit code.
- A usage limit stops every agent at once; the ledger says who was doing what. After the reset,
  continue each standing agent with one message; start per-issue agents again from their issue.

## Context thresholds and rotation

- Two thresholds (profile "Budgets"; defaults: agents 250k soft, 400k hard; coordinator 250k
  soft, 450k hard on any model, as its context grows with every merge and message).
  `check-context.sh --profile <ledger>` applies the role's pair, `--role coordinator` forces the
  coordinator's. Context is measured, never self-reported from memory: the rotation guard hook
  measures the coordinator's on every owner turn, `review-merge.md` step 9 an agent's before its
  Next; a report's `Context:` line (the agent's own reading of the session tool) is the fallback.
- **Agent** past soft: the owner decides. The agent tells the owner its context, the soft and
  hard figures and what each further call re-reads (that whole context), and asks: go on here,
  or rotate. It asks again when its context passes the midpoint of soft and hard (the warning
  hook's midpoint line, where it prints one). With no answer: no new issue; it finishes the
  current one (PR, gate green), writes its handover and is replaced; never stop it mid-task.
- **Agent** past hard, whatever the owner said at soft: it stops at the next safe point
  (commit, push), writes a full handover, reports "blocked: rotate".
- **Coordinator** past soft: rotate at the next owner desktop turn; past hard: in this turn
  (the rotation guard reminds, and blocks past hard). Never rotate while a
  background subagent runs: wait for it, or note "running: <agent>, <task>" in the handover. On
  Remote Control the rotation also becomes the first Owner queue item.
- The handover is written **before** the session's last PR merges: the coordinator archives a
  `per-issue` session right after its PR merges, and its context is gone.
- `standing` past a threshold (past soft: unless the owner keeps it): handover note, fresh
  session with the same name, archive the old one. `per-issue` sessions write no handover
  file: at soft they just finish the issue; at hard they write done, left, commands to re-run and traps into the PR (or the issue if no PR yet).
