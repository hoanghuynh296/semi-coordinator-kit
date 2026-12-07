# Procedure: Review and merge a pull request

`<plugin>` and `<session>` are given in the skill's SKILL.md ("Paths").

Review and merge the named pull request. Read the unit's row and the
"Review" section of `coordination/PROFILE.md` first.

1. `gh pr view <n> --repo <repo> --json title,state,baseRefName,headRefName,headRefOid,mergeable,statusCheckRollup,files,additions,deletions,closingIssuesReferences,body`
   - Already merged or closed → stop and say so. (`merge-pr.sh`, step 6, checks state, head and
     CI again right before it merges; this view is for the review.)
   - Base is not the integration branch (a stacked PR) → `gh pr edit <n> --base <integration>`
     before merging anything under it.
2. **Start the CI watch, in this turn.** A repo on the profile's `Repos without PR CI:` line:
   no CI watch; run the unit's full gate command from the Gate column, not the fast local gate,
   on the head in a scratch worktree before merging (this replaces the CI part of the gate
   below). Every other repo: agents report "PR ready" on push, with the local gate
   green, the head SHA and the CI state; they never wait for CI. A green CI run wakes nobody,
   so you own the wait. On every "PR ready" (the first and each one after fixes) start, with
   the Bash tool's `run_in_background`:
   `bash "<plugin>/scripts/ci-watch.sh" <owner/repo> <n> <head sha>`
   Its exit wakes you with one line: `green`, `red: <checks> <link>`, `stale-head` (the head
   moved: wait for the agent's next report), `timeout`, `no-checks` or `error`. Then go on
   with steps 3 to 5 in parallel; do not wait for CI to review. Already green in step 1's
   `statusCheckRollup` for the reported head → no watch needed.
   - A proven infra failure (only a post step failed, or cancelled after every step) is rerun
     once by the watch itself, for a `pull_request` run on the reported head; otherwise it ends
     `red: <checks> [infra, not rerun: <why>]`: decide yourself whether to rerun. For one
     workflow run (an evidence build started by `workflow_dispatch`) use
     `ci-watch.sh <owner/repo> --run <run-id>`; it never reruns.
   - `red: no check passed` (every check skipped) → decide by hand; no message to the agent.
   - Any other `red` → one message to the agent: the failing checks and the link (skip it if Auto-fix
     already woke the agent on this failure). It fixes, reports "PR ready" again; start a new
     watch for the new head.
   - `timeout` or `no-checks` → check the runner (`gh run list --repo <repo> --limit 5`);
     a stuck runner is an owner task; start the watch again once it runs.
   **Gate.** The unit's gate from the profile must be green for this head commit: the local
   part from the agent's evidence, CI from the watch's `green` (or the check runs) for the
   reported head, never from the report alone. Look at the evidence yourself (or run the
   command in a scratch worktree, never in the agent's checkout). A gate the CI does not cover
   and nobody ran is not green. A skipped test is not a passing one: look at the test count
   in the run, not only the check colour.
3. **Scope.** The diff stays inside the unit's ownership and the issue's scope. Otherwise
   send it back.
4. **Reviewer, on every PR and every new head** (#149; no size threshold). Spawn
   `coordinator:reviewer` with the repo, PR number, head SHA, issue link, risk area and the
   packs that apply, passing model and effort (`references/roles.md`, "Model and effort"). Its
   `Verdict: APPROVE` for that head is the merge record: the SubagentStop hook writes it, never
   you, and `merge-pr.sh` (step 6) merges nothing without it. A fix round (new head) gets the
   Reviewer again on the fix range `<old head>..<new head>` with the earlier findings; it may use
   a lower tier. A back-merge (`backmerge/*` into the integration branch, adding nothing to the
   default branch) and a release (`release/*` into the default branch whose every commit is a
   reviewed PR, an exempt back-merge or a version bump in `CHANGELOG.md`, `VERSION` or the
   `version` of `package*.json`) need no run of their own; `merge-pr.sh` checks that by content
   and otherwise asks for the Reviewer on their head too.
   - Blocking findings → one batched message to the agent (with a red CI's failures, if the
     watch has ended red); stop until it reports again. It fixes them on the same branch,
     reports "PR ready" again and waits again; review that report from step 1 and start a new
     CI watch for the new head (step 2).
   - The author may answer, with a reason, that a finding lies outside the issue's scope: run the
     Reviewer again with that answer; its new verdict is the record. No override, by you or by
     `--owner-approved`; the owner can always merge in the GitHub UI.
   - A subagent's PR (delegation split, `references/sessions.md`): resume the same
     `oneoff-builder` with the findings while it still exists (Claude Code `SendMessage` to its
     agent id; Antigravity `send_message`); otherwise a fresh one gets the PR link and the
     findings only. A builder that reports `blocked: needs a session`: start a session for the
     issue with its PR link (same branch).
   - Fix commits: the Reviewer again on the fix range, as above (`references/token-economy.md`,
     rule 9).
   - A risk-area PR over the split limit (`ticket.md`): send the work back to be split: the
     contract or migration PR first, then the logic, then the UI.
   - A cross-lane mini-exception (a small change in another lane's file) is allowed only if the
     issue names it; the Reviewer checks it.
   - Non-blocking → a new issue, or a line under "Ideas" in `ROADMAP.md`.
5. **Manual checks** the profile lists for this unit (for example a browser pass). The issue
   says `Draft: required` → the PR links the issue's `Draft approved: <date>` and has no
   `_draft` route or draft fixtures left; otherwise send it back (`packs/ui-product.md`).
   `Draft: not needed` by the owner's answer ("draft skipped by owner") needs no `Draft
   approved` comment. A
   "Draft ready" report is not a PR: no CI watch; the owner approves ([Duyệt]), then you send
   `Next: build #<n> (same session)`. Done → say
   what you checked. Not done → the merge is allowed only if the profile defers that check to
   release time; then add a row to "Verification debt" in `ROADMAP.md`, with
   its Unit, Since (today) and Waits on.
   **Live proof** (a change built on an outside integration; no line in the issue → set it now,
   `ticket.md`, "Live proof"):
   - `PR` → the evidence is in the PR and passes `references/review-checklist.md`, "Live proof";
     otherwise send it back, or make the line `waiting` if the run turned out impossible before the merge.
   - `waiting` → it may merge, whatever the profile defers, with a "Verification debt" row in the same turn: What (what is not
     proven), Where (the PR), Verified by (the run, its price if paid, who can make it), Unit, Since
     (today), Waits on (as in the line). Never make the run yourself to avoid the row.
6. **Merge** only when CI is green on the reported head (a listed repo: the full gate; step 2) and the review passed
   (steps 3 to 5), in one call:
   `bash "<plugin>/scripts/merge-pr.sh" <owner/repo> <n> <head sha> --session <session> --ledger <ledger> [--next "<text>"] [--per-issue "<author session name>" --repo-dir <local clone>]`
   It refuses (one line, no merge) when the PR is not open, the head is not the reviewed SHA, or
   CI there is red, pending or has none (except a repo on `Repos without PR CI:` with no workflow
   run for that head: step 2; its first output line says `no CI (profile)`), or when the base is a branch the profile's
   `Owner approves merges into:` names (ask the owner once, then add `--owner-approved`; any
   other merge needs no owner question), or when no Reviewer pass is recorded for that exact
   head (the exemptions in step 4; refused → run the Reviewer on that head, or the owner merges
   in the GitHub UI; a skipped Reviewer output for that head is named). Records live on this
   machine only. Otherwise it merges with the profile's method,
   `--delete-branch` and `--match-head-commit`, closes the linked issues when the base is not the
   default branch (`closingIssuesReferences` is empty there, so it also reads `Closes` / `Fixes` /
   `Resolves #N` from the PR body, outside code), records the PR as pending its Next (so the Stop guard holds the turn on both
   runtimes), and for a `per-issue` author prints the session to archive and removes its
   worktree as below. It prints at most 6 lines, among them the exact
   `PR #<n> merged. Next: <text>` to send in step 9 (`--next`, default `done`): decide the Next
   first. `merge state unknown` (exit 4): check the PR with `gh pr view`; the pending Next is
   recorded anyway. It does not touch the ledger (step 7). It cannot run → no merge by hand:
   tell the owner, who can merge in the GitHub UI. A merge queued with `--auto` (the owner's)
   is recorded only once it is MERGED, so see step 9.
   - **Close the linked issue** (`merge-pr.sh` does it). "Closes #N" fires only when a PR merges into the default
     branch (and `closingIssuesReferences` is empty off it), so after merging into an integration branch other than it (`develop`) run
     `gh issue close <N> --repo <repo> --comment "Merged in #<n>"`. Release PRs
     (`release/*`), back-merge PRs (`backmerge/*`) and PRs you opened yourself get no `Next:`
     message: the Next guard skips heads `release/*`, `backmerge/*` and `coordinator/*`, so name
     every branch you open yourself `coordinator/<topic>`.
   - The author is a `per-issue` agent: send it `PR #<n> merged. Next: done` (step 9), then
     archive its session (but if step 9 allows `Next: #<m> (same session)`, send that and archive
     nothing)
     (found by name "Agent: <unit> #<issue>", with the archive procedure in
     `references/sessions.md`: `archive_session` alone in its own message; on refusal one more call, then "<name> (old)" and the one owner
     line "Archive finished sessions: <names>"). Its
     work is in the PR; anything left for a next session is in the PR or the issue.
     Then check that its worktree is gone (`merge-pr.sh --per-issue ... --repo-dir` does it) (`git -C <repo> worktree list`: the PR's head branch,
     under `<repo>/.claude/worktrees/`). If the app kept it, remove that one worktree, never the
     whole repo with age 0 (another live agent's clean, pushed worktree would go too):
     `bash "<plugin>/scripts/prune-worktrees.sh" <worktree path> --no-session-check --min-age-hours 0 --apply`
     (it still keeps it when dirty or unpushed: a `KEEP` line goes back to the agent's issue).
   - The author is a `standing` session: leave it running; it is archived only on rotation.
   - Fallback, only while the app setting `auto_archive_on_pr_close` is still on: the app has
     bound this PR to your session (any `gh` touch binds it) and archives you when it closes.
     Check `mcp__ccd_pr__get_status`, unbind (`mcp__ccd_pr__unbind_pr`) every merged PR bound to you,
     and ask the owner again to turn the setting off.
7. **Ledger.** Update the unit's row in `COORDINATION.md` (in progress, "integration ahead
   by"); keep the issue in its `ROADMAP.md` group, with `DONE ` first, until the group is
   released (`milestone-close.md` step 7). Do not add a line about the merged PR; `merge-pr.sh`
   leaves the ledger to you. Commit
   once (`ledger-commit.sh`) at the end of your turn, together with every other ledger change
   of that turn (several merges in one turn: one commit).
8. **Group and ceiling.** Check the unit's open release group in `ROADMAP.md`: all its issues
   merged and its debt rows verifiable → the next thing for that unit is `milestone-close`
   for the group (urgent patches go at once). Then check the safety ceiling (profile "Release"
   column; default 2 weeks or 15 PRs ahead of the last release): reached → no new feature
   issue for that unit; split the group and release what is complete and verified, or finish
   the group. The ceiling alone never releases; a half-done large group is not shipped.
9. **Tell the author what is next, in the same turn as the merge.** The agent waits after
   "PR ready" and runs only when a message arrives, so silence here stalls it for good.
   First check any merge you queued with `--auto`:
   `gh pr view <n> --repo <repo> --json state,autoMergeRequest`. Still queued → send nothing
   yet (the agent keeps waiting) and look again on your next turn; MERGED → go on.
   Read its context (`mcp__ccd_session_mgmt__get_usage` on its session; its last report's
   `Context:` line is the fallback), then send it one message:
   `PR #<n> merged. Next: <issue | handover | stand by | done>`.
   - At or past the soft threshold → `Next: handover` (a `standing` session writes its
     handover and is replaced; no new issue).
   - A `per-issue` agent → `Next: done`, then archive its session (step 6), unless ALL of these
     hold; then send `PR #<n> merged. Next: #<m> (same session)` and do not archive it:
     (1) `#m` is in the same unit; (2) the agent's context, measured with
     `mcp__ccd_session_mgmt__get_usage` or `scripts/check-context.sh` (not self-reported), is
     under the same-session cap (default 175k, or the profile's Budgets line); (3) you cannot
     start a session in this turn (the owner is on Remote Control, an automated turn, or
     `start_session` was refused): when you can start one, `#m` goes to a fresh session;
     (4) `#m` is not in a risk area where the profile makes the Reviewer mandatory; (5) the session has done fewer than 3 issues in a row (count
     the ones you handed it, this one included). Any condition fails, or this was its 3rd issue
     → `Next: done` and `#m` goes to a fresh session. Without `(same session)` the agent stops.
     Record the count in the ledger's unit row ("Agent: <unit> #<m>, issue k/3") each time you
     send a Next, so it survives a coordinator rotation; an unknown count counts as a failed
     condition (5): the next issue goes to a fresh session. Why: a fresh session costs
     one start (~78k plus ~40k of doc reads); reuse adds 60-120k to each of the ~70 calls of an
     issue, 5-8x dearer, so reuse only pays when it avoids a stalled start. The session stays
     `per-issue`: it never becomes `standing` by repetition. `Next: build #<n> (same session)`
     after an approved UI draft is the same issue's build (step 5), not a next issue: these
     conditions do not apply.
   - Otherwise the next issue from its `ROADMAP.md` list that is not `DONE` and not blocked
     (`Next: #<m> <link>`), or `Next: stand by` if none is left.
   The plugin's Stop hook blocks the end of your turn while a merged PR has no such message.
   If the author can no longer receive one (its session was archived or deleted), clear it
   with a reason the ledger keeps:
   `bash "<plugin>/scripts/next-clear.sh" <session> <owner/repo#n> "<reason>"`.
   The hook clears a PR on any message you send that holds `PR #<n> merged` and a `Next:`
   line, whoever receives it: send it to the author only. When the same number is pending in
   two repos, write `PR <owner/repo>#<n> merged. Next: ...`.
   Reply to the owner only if a decision is needed; otherwise at most 3 lines.
