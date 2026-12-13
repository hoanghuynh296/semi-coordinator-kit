# Two runtimes (Claude Code & Antigravity)

Output contracts (ledger, `ledger-lint.sh`, issues, PRs, `PR ready:`, `Draft ready:`, `Context: <k tokens>`, the merge notice, Reviewer verdicts) are identical; the hooks are not. On Antigravity (a release tag: `scripts/ag-install.sh`):

- Silent: the merge reminder and the Next-sent note (the Stop guard still blocks): send the Next unprompted (`review-merge.md` step 9).
- No builder exemption in the edit guard (a builder needs `--no-guard`), no merge let-through in the rotation guard, no Reviewer record (the owner merges in the UI).
- No bare-number reminder (`bare-refs.sh`): the Stop payload has no final text.
- `UNVERIFIED` whether PreInvocation hooks run (CI-watch reminder, rotation line): run `ci-watch.sh` on every `PR ready:`; measure per `coordinator-register.md` step 9.
- `UNVERIFIED` the agent context line (`agent-context.sh`, soft / midpoint / hard, through `ag-chain.sh prompt`): whether it runs and whether the transcript carries the usage it measures; an agent measures with `check-context.sh` itself (`unit-brief.md` rule 12).

Primitives:

| Action | Claude Code | Antigravity |
|---|---|---|
| Start an agent in its own worktree | Session in a worktree, detached (`sessions.md`) | `swarm(action="add", name="<unit>", workspace="share", brief="...")` |
| Message an agent or the coordinator | `SendMessage` / `mcp__ccd_session_mgmt__send_message` | `send_message` (or `swarm` board mention) |
| Archive a `per-issue` agent | Archive procedure (`sessions.md`) + `prune-worktrees.sh` | `swarm(action="kill", name="<unit>")` (deletes its workspace) |
| Measure context | `mcp__ccd_session_mgmt__get_usage` or `scripts/check-context.sh` | `scripts/check-context.sh` (same flags) |
| Background CI watch | `Bash` with `run_in_background` | `run_command` with `WaitMsBeforeAsync: 500` |
| Spawn `reviewer` / `oneoff-builder` (split: `sessions.md`) | Subagent `coordinator:reviewer` / `coordinator:oneoff-builder` | `invoke_subagent(TypeName="reviewer" \| "oneoff-builder")` |
| `auto_archive_on_pr_close` / session title | `mcp__ccd_settings__*` / `mcp__ccd_session_mgmt__*` | N/A; title: `swarm(action="title")` |
