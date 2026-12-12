# Procedure: Close a milestone or release a unit

`<plugin>` and `<session>` are given in the skill's SKILL.md ("Paths").

Close the named milestone, or release the named unit. A release is one release group
(or a patch batch, or an urgent patch). The profile says what a release
is for each unit, who performs it, and which checks come first.

1. **Nothing open.** Every issue of the milestone (or every item ahead of the release point in
   the unit's backlog) is merged or explicitly moved. For a group: every issue of
   `Group <name>` is merged; a large group is never released half done, and a group cut
   by the safety ceiling is split so that the released part is complete on its own. Open ones → list them and stop.
2. **Gate on the integration branch** green for the commit you will release, evidence checked
   by you.
3. **Verification debt.** Go through the unit's rows in "Verification debt" in `ROADMAP.md`.
   Run each check that can be run now (manual browser pass, a run on the real stack, QA's
   verdict per exit criterion when QA is on). Failures → fix issues, stop. What still cannot
   be verified stays on the list, its row with Unit, Since and Waits on, and goes into the release notes as `UNVERIFIED`.
4. **Release notes per group** (one message, or the release PR body; one section per group
   in the release): what changed in plain words; what apps must do (migration, new config;
   "nothing" for a small group); what was verified and how; what is still `UNVERIFIED` and
   why; three to six steps to try per flow; anything the owner must do on deploy.
5. **Release** per the profile:
   - coordinator-released unit: do it, then check the result. One release standard for
     repos with a `develop`: branch `release/vX.Y.Z` from `develop`, PR into `main` (head
     `release/vX.Y.Z`, never `develop`, so delete-branch-on-merge is safe and the Next guard
     skips it). Merge the release PR with a **merge commit, never a squash** (a squash makes
     later back-merges diverge). Tag the merge commit, then the back-merge (step 6). A repo
     released by tag only: tag the integration branch and publish.
   - Deploy (when the profile's "Deploy" section has one): only after the owner approved the
     release. The deployer is the product's coordinator unless the profile names another. Run the
     smoke; a red smoke stops and reports to the owner, with no automatic rollback (rollback is the
     owner's call unless the profile says otherwise).
   - owner-released unit: prepare it and ask the owner. Do not merge it yourself unless the
     owner delegated this release in this session; a delegation is written into
     `COORDINATION.md` with its date and deleted afterwards.
6. **Back-merge** (repos with a `develop`): after the tag, merge `main` into `develop` (a PR
   from a `backmerge/vX.Y.Z` branch cut from `main`, or a fast-forward if `develop` has not
   moved), so `develop` holds the release commit. Never delete `develop`. On a conflict:
   resolve it on the `backmerge/vX.Y.Z` branch (never on `develop` or `main`), re-run the gate
   there, and never force-push `develop` or `main`.
   **Branch names:** the coordinator's own PRs use `release/vX.Y.Z`, `backmerge/vX.Y.Z` or
   `coordinator/<topic>` heads; the Next guard exempts exactly these (header of
   `hooks/merge-reminder.sh`; `$COORDINATOR_GH_LOGIN` also exempts by author, never set it to an account agents share).
7. **Ledger.** A **large** group first moves to "Reviews due" in `ROADMAP.md` (section missing →
   add it from `templates/ROADMAP.md`): one row with unit, group and version, its `Why:` and
   `Measure:` (no `Why:` line → take it from its issues; no measure → `none`) and a review
   date when its effect can be seen (default: 4 weeks after the release). Never delete a large
   group before its row is written; the released part of a split group gets its own row. Then
   update the unit's row (released = the new version, ahead by 0), remove the
   released group and its cleared debt rows, close the milestone in `ROADMAP.md` and on GitHub. Lint, commit, push.
8. **Coordinator kit unit only** (the project that releases this kit): after the tag, open a PR
   in `hoanghuynh296/semi-plugins` (precondition: it is public and holds the `coordinator`
   entry) that sets the `coordinator` entry's `ref` and `version` to
   the new tag; the release is done when that PR is merged and `claude plugin marketplace
   update semi` shows the new version. Then install the release on every runtime (README
   "Releasing the kit": `claude plugin marketplace update semi`, `ag-install.sh`,
   `ag-install.sh --check` says `ok`), then send
   every project coordinator ONE message: `Kit vX.Y.Z released. Upgrade: <the release's
   Upgrade items (one ordered list when the kit's `CHANGELOG.md` has it, as for 0.14.0), or none>. Rotate at the next safe point; then the audit's kit upgrade.` (one message
   each, all in one batch; the list of coordinators is the group's registry, or the sessions
   titled `Coordinator: `). Skip a coordinator only when its project is archived.
9. Measure contexts; replace `SOFT` and `HARD` sessions before the next stretch. If the unit
   was in a feature freeze because of its safety ceiling, the freeze ends here.
