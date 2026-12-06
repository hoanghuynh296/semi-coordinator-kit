# Procedure: Start a milestone or a stretch of work

`<plugin>` and `<session>` are given in the skill's SKILL.md ("Paths").

Start the named milestone or stretch of work. Reread `references/pitfalls.md`.

1. Take the content and exit criteria from `coordination/ROADMAP.md` (milestone cadence) or
   the top of each unit's backlog (continuous cadence). Split it into issues, one unit each,
   each small enough for one PR. Include:
   - the contract issue first, if the stretch adds or changes an interface between units;
   - a QA issue (acceptance tests from the exit criteria) when the profile has QA on;
   - Platform issues for shared or root files when the profile has Platform on.
2. Create each issue with the `ticket` procedure. Issues that depend on the contract say
   "depends on #<n>" and are not handed out until it merges.
   **Specs.** For each issue with a Spec section, before anyone is started on it (a section that
   is only `Spec: #<first issue>` follows that issue's approval):
   - Run one `coordinator:reviewer` per spec, all in one message and in the foreground where the
     runtime can (the starts in step 4 must stay in this owner turn). Brief: "spec review", the
     repo, "issue #<n>" (never "PR"), the risk area, the packs; model and effort as for a first
     review of risky work.
   - `APPROVE` → comment `Spec approved: <date>` on the issue. `CHANGES REQUIRED` → edit the issue
     body and run it again the same way, told what changed and the earlier findings.
     `BLOCK`, or still no approval after two rounds of changes → the issue is not handed out; the
     open point goes to the owner queue.
   - Not approved by step 4 → that issue goes to "Pending starts"; the other issues start.
   An approved spec does not replace the Reviewer on the PR (`review-merge.md` step 4).
3. Order each unit's list in `ROADMAP.md`. Update `COORDINATION.md` (in progress per unit).
   Commit the ledger (`ledger-commit.sh`).
4. **Staff it now, in this turn** (sessions can only be started from the owner's own message),
   within the staffing caps (`references/sessions.md`, "Staffing caps": at most 5 agents
   working at once and 10 starts per owner message on Claude Code; the rest go to "Pending
   starts" and start on the next owner turn; another repo's agent only as `user_asked`, never
   a card):
   - Draft question first: for each issue still `Draft: ask owner` (UI unit, a draft is
     possible), end this turn asking the owner once for all of them, with `wrap_up` actions
     [Làm nháp] / [Bỏ qua nháp] in the profile's owner language (`packs/ui-product.md`, "Ask
     first (C-063)"). The answer turn is the start turn: set `Draft: required` / `not needed`
     on each issue, then start the agents. [Bỏ qua nháp]: no draft phase in the brief.
   - Split first: per issue, subagent or session by the delegation split
     (`references/sessions.md`, "Subagent or session"; the profile's `Delegation:` line wins).
     Self-contained one-round work outside the risk areas, under about 150k: a background
     `oneoff-builder` (model and effort passed per the `Run:` line; own worktree `<unit>/.claude/worktrees/builder-<name>`); feature issues,
     risk areas, `Draft: required` UI and multi-round work: a session, as below.
   - `standing` units with a live session: one message with its next ONE issue, if it is
     standing by. An agent with a PR in review gets its next issue in the merge notice
     (`PR #<n> merged. Next: #<m>`, `review-merge.md` step 9), not before.
   - `standing` units without a session, and `per-issue` units: start a fresh session, named
     per the profile, with the issue's `Run:` tier and
     effort (`references/roles.md`, "Model and effort": a level above yours is raised right
     after the start; a missing line you add first), background from
     `references/templates/unit-brief.md` (plus `platform-brief.md` / `qa-brief.md`), prompt =
     the link of its one issue. Start each in its own worktree and detach it right away if it is nested
     (`references/sessions.md`; the brief tells the agent to detach itself if that is refused). The brief names
     "Coordinator: <project>" as the session it reports to by message.
   - Cannot start sessions (owner on Remote Control, the coordinator runs as a terminal CLI
     session, or the tool is unavailable): launch the same briefs as background
     `oneoff-builder` subagents, each with its own worktree `<unit>/.claude/worktrees/builder-<name>`
     (the guard lets a builder write there on Claude Code; on Antigravity re-register this
     session with `--no-guard` first, its hook input names no subagent). The coordinator
     still writes no unit code. Convert to sessions (and, after `--no-guard`, re-register with
     the guard on) when the owner is back at the desktop.
5. Reply to the owner in at most 8 lines: issues created (numbers), who is doing what, what
   waits on the contract, any owner-side task this stretch needs.
