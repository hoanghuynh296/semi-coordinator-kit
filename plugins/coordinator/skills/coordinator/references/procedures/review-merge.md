# Procedure: Review and merge a pull request

`<plugin>` and `<session>` are given in the skill's SKILL.md ("Paths"). Read the unit's row and
the "Review" section of `coordination/PROFILE.md` first. Fallbacks: the appendix.

1. `gh pr view <n> --repo <repo> --json title,state,baseRefName,headRefName,headRefOid,mergeable,statusCheckRollup,files,additions,deletions,closingIssuesReferences,body`
   Merged or closed → stop and say so. A stacked PR → `gh pr edit <n> --base <integration>`
   before merging anything under it.
2. **CI watch, in this turn.** Agents report "PR ready" on push and never wait for CI; a green
   run wakes nobody, so you own the wait. On every "PR ready" (each fix round too), unless
   step 1 shows green for the reported head, start with `run_in_background`:
   `bash "<plugin>/scripts/ci-watch.sh" <owner/repo> <n> <head sha>`, then do steps 3 to 5
   without waiting. Its exit line:
   - `green` → go on. `stale-head` → wait for the agent's next report.
   - `red: <checks> <link>` → one message to the agent (unless Auto-fix already woke it); it
     fixes and reports again; start a new watch for the new head. `red: no check passed` or
     `[infra, not rerun: <why>]` → decide by hand (one evidence run: `ci-watch.sh <owner/repo> --run <id>`).
   - `timeout` / `no-checks` → `gh run list --repo <repo> --limit 5`; a stuck runner is an
     owner task; watch again once it runs.
   A repo on the profile's `Repos without PR CI:` line: no watch; run the unit's full gate
   command (Gate column) on the head in a scratch worktree instead.
3. **Scope and gate** are the Reviewer's check: you act on its reply (step 4) and on the watch.
4. **Reviewer, on every PR and every new head.** Spawn `coordinator:reviewer` with repo, PR,
   head SHA, issue link, risk area and packs, with model and effort per `references/roles.md`,
   "Model and effort". Its `Verdict: APPROVE` for that head is the merge record: the
   SubagentStop hook writes it, never you, and `merge-pr.sh` merges nothing without it. An exempt
   back-merge (`backmerge/*`) or release (`release/*`) PR needs no Reviewer run of its own;
   `merge-pr.sh` checks that by content.
   - Read its `Scope:`, `Unverified:` and `Tests missing:` lines: outside the unit or the issue →
     send it back; a check the gate needs and nobody ran → not merged.
   - The verdict decides. `CHANGES REQUIRED` or `BLOCK` → one batched message (with a red CI's
     failures); the agent fixes on the same branch, reports "PR ready" again and waits again: from step 1, with a new CI watch for
     the new head. Fix commits get the Reviewer on the fix range `<old head>..<new head>` with
     the earlier findings, a lower tier allowed (`references/token-economy.md`, rule 9).
   - The author may answer, with a reason, that a finding is outside the issue's scope: run the
     Reviewer again with the answer; its verdict is the record. No override, by you or by
     `--owner-approved`; the owner can always merge in the GitHub UI.
   - A subagent's PR: fix rounds per the delegation split in `references/sessions.md` (findings only).
   - A risk-area PR over the split limit (`ticket.md`): back to be split, the contract or
     migration PR first, then logic, then UI. A cross-lane mini-exception only if the issue names it.
   - `low` findings are non-blocking → worth doing: a new issue, or a line under "Ideas" in `ROADMAP.md`.
5. **Manual checks** the profile lists for this unit. `Draft: required` → the PR links the
   issue's `Draft approved: <date>` and has no `_draft` route or fixtures left (`packs/ui-product.md`;
   a "Draft ready" report is not a PR: no watch). Done → say what you checked. Not done → merge
   only if the profile defers it to release time: the merge note says `UNVERIFIED: <what>`, with
   a "Verification debt" row in `ROADMAP.md` (Unit, Since today, Waits on).
   **Live proof** (a change built on an outside integration; no line in the issue → set it now,
   `ticket.md`, "Live proof"):
   - `PR` → the evidence is in the PR and passes `references/review-checklist.md`, "Live proof";
     otherwise send it back, or make the line `waiting` if the run turned out impossible before the merge.
   - `waiting` → it may merge, whatever the profile defers, with a "Verification debt" row in the same turn: What (what is not
     proven), Where (the PR), Verified by (the run, its price if paid, who can make it), Unit, Since
     (today), Waits on (as in the line). Never make the run yourself to avoid the row.
6. **Merge**, only when CI is green on the reported head and steps 3 to 5 passed; decide the
   Next first:
   `bash "<plugin>/scripts/merge-pr.sh" <owner/repo> <n> <head sha> --session <session> --ledger <ledger> [--next "<text>"] [--per-issue "<author session name>" --repo-dir <local clone>]`
   It checks again, merges, closes the linked issues, records the pending Next and, for a
   `per-issue` author, names the session to archive and removes its worktree; a refusal is one
   line saying why. A base the profile's `Owner approves merges into:` names: ask the owner once,
   then `--owner-approved`. It cannot run → no merge by hand: tell the owner (GitHub UI).
   - A `per-issue` author: send it the merge notice (step 9), then archive its session (archive
     procedure, `references/sessions.md`), unless the Next is `#<m> (same session)`.
   - A `standing` author: it keeps running; it is archived only on rotation.
   - Branches you open yourself are named `coordinator/<topic>`; with `release/*` and
     `backmerge/*` they get no Next.
7. **Ledger.** Update the unit's row in `COORDINATION.md` (in progress, "integration ahead by");
   keep the issue in its `ROADMAP.md` group, with `DONE ` first, until the group is released
   (`milestone-close.md` step 7); no line about the merged PR; one commit (`ledger-commit.sh`)
   at the end of the turn with every ledger change of that turn.
8. **Group and ceiling.** Open group all merged and its debt rows verifiable → `milestone-close`
   for it next (urgent patches at once). Safety ceiling (profile "Release" column; default 2
   weeks or 15 PRs ahead of the last release) reached → no new feature issue for that unit;
   split the group and release what is complete and verified, or finish it. The ceiling alone
   never releases.
9. **Tell the author what is next, in the same turn as the merge**; silence stalls it for good.
   A merge you queued with `--auto`: `gh pr view <n> --repo <repo> --json state,autoMergeRequest`;
   still queued → send nothing yet, look again next turn. Read its context
   (`mcp__ccd_session_mgmt__get_usage`; fallback its last `Context:` line), then send one message
   `PR #<n> merged. Next: <issue | handover | stand by | done>`:
   - Author past hard, or at or past soft with no further work for it → `Next: handover` (no new
     issue).
   - Author at or past soft, further work `#m` for it → ask the owner, with the context figure:
     keep this session for `#m`, or hand over. Keep → `Next: #<m> (same session)` (a `standing`
     agent: `Next: #<m> <link>`); hand over → `Next: handover`. No owner in the turn, or the turn
     ends before the answer → `Next: stand by` and one owner-queue line, never a new issue. The
     owner's "keep" overrides conditions (2), (3) and (5) below; (1) and (4) still hold, and where
     one fails, `#m` goes to a fresh session.
   - A `per-issue` agent → `Next: done`, unless ALL hold, then `PR #<n> merged. Next: #<m> (same session)`
     and no archive: (1) `#m` is in the same unit; (2) its measured context is under the
     same-session cap (default 175k, or the profile's Budgets line); (3) you cannot start a
     session in this turn (Remote Control, an automated turn, `start_session` refused);
     (4) `#m` is not in a risk area where the profile makes the Reviewer mandatory; (5) it has
     done fewer than 3 issues in a row, this one included. Record "Agent: <unit> #<m>, issue k/3"
     in the unit row; an unknown count fails (5). Else `#m` goes to a fresh session; the session
     stays `per-issue`. Why: a fresh session costs one start (~120k);
     reuse adds 60-120k to each of an issue's ~70 calls. `Next: build #<n> (same session)` after
     an approved draft is the same issue (step 5): these conditions do not apply.
   - Otherwise the next not-`DONE`, unblocked issue of its `ROADMAP.md` list (`Next: #<m> <link>`),
     or `Next: stand by`.
   Any message holding `PR #<n> merged` and a `Next:` line clears the pending Next, whoever receives it: send it to the
   author only; the same number pending in two repos → `PR <owner/repo>#<n> merged. Next: ...`.
   To the owner: only a needed decision, else at most 3 lines.

## Appendix: fallbacks

- **Author can no longer receive the Next** (archived or deleted):
  `bash "<plugin>/scripts/next-clear.sh" <session> <owner/repo#n> "<reason>"` (the ledger keeps the reason).
- **Archive refused:** the archive procedure in `references/sessions.md` (one more call, then
  "<name> (old)" and the owner line).
- **Worktree kept** after a `per-issue` merge (`git -C <repo> worktree list`): remove that one,
  never the whole repo with age 0:
  `bash "<plugin>/scripts/prune-worktrees.sh" <worktree path> --no-session-check --min-age-hours 0 --apply`
  (a `KEEP` line goes back to the agent's issue).
- **`auto_archive_on_pr_close` still on:** `mcp__ccd_pr__get_status`, unbind every merged PR
  bound to you, ask the owner again to turn the setting off.
- **`merge state unknown`** (exit 4): check with `gh pr view`; the pending Next is recorded anyway.
