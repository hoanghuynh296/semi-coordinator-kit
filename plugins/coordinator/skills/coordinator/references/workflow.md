# Workflow (index)

The same lifecycle in every project; "per the profile" means `coordination/PROFILE.md`. Each
step has one home; read it when the step comes.

| Step | What happens | Home |
|---|---|---|
| Start | New project: hear, challenge, plan, approval, then create. Existing project: read, propose a profile, approval, then migrate. Both end with registering and one audit. | `procedures/kickoff.md`, `procedures/adopt.md`, `procedures/coordinator-register.md` |
| Plan | Milestone: issues from its exit criteria, contract first. Continuous: each unit's `ROADMAP.md` list ordered, the next items as issues. | `procedures/milestone-start.md`, `procedures/ticket.md`, `templates/task-issue.md` |
| Hand out | One issue per agent; session or subagent; starting, naming, caps. | `sessions.md`, `templates/unit-brief.md` |
| Agent's loop | Branch, commits, PR, local gate, `PR ready:` report, wait, fixes. | `templates/unit-brief.md` |
| Review and merge | CI watch, gate, scope, Reviewer, manual checks, merge, merge notice, archive, ledger, group and ceiling. | `procedures/review-merge.md`, `review-checklist.md` |
| Release | Group complete: verify, notes, release, back-merge, debt cleared. At the ceiling: no new feature issue; split or finish the group (the ceiling alone never releases). | `procedures/milestone-close.md` |
| Keep state | Ledger committed after every merge, decision, release, session change and owner answer; one audit per working day and before every handover. | `state-files.md`, `procedures/audit.md` |
| Rotate | Thresholds, soft and hard, handover, replacement, usage limits. | `sessions.md`, `procedures/handover.md` |
| Measure | Context by the session tools, tokens at every release or milestone close. | `sessions.md`, `procedures/token-audit.md`, `token-economy.md` |
