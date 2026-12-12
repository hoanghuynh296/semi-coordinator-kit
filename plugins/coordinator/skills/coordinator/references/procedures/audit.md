# Procedure: Audit the coordination state

`<plugin>` and `<session>` are given in the skill's SKILL.md ("Paths").

Goal: the ledger matches GitHub and the profile, nothing is stale, and nothing waits on a lost
message. Run this once per working day, before every handover, and whenever the ledger feels wrong.

## Run the checks

Save `mcp__ccd_session_mgmt__list_sessions` (`include_archived: false`, `limit: 200`) as JSON to
a scratch file, then, with every unit checkout and the longest command timeout:

`bash "<plugin>/scripts/audit-check.sh" <ledger-dir> <each unit checkout> --sessions <file> --apply`

It prints only findings, each with what to do: act on them all. An `unchecked` line is a check
you do by hand or run again (`--list` names every check); a list as long as its `limit` is listed
again with a higher one, passed as `--limit <n>`. `--apply` removes finished worktrees
only (report the space freed). A preview that must stay needs `git worktree lock`. Generated
files a unit's tools write into a worktree (for example `apps/*/AGENTS.md`) go in the profile and
are passed as `--discard`. A group coordinator adds `--prune-root <the group's root folder>`.

## Judge what no script can

- **Reviews due** (`ROADMAP.md`): for each row past its date, review it yourself, do not queue it
  for the owner: compare the measure with what GitHub and the project show; measure `none` →
  judge whether the why still holds. Then delete the row (one line in the report) or set a later
  date and say why. Work it shows goes to an issue. Ask the owner only to drop or redirect
  something. Fix rows with a missing field or an unreadable date.
- **Verification debt:** every `UNVERIFIED` in recent merge notes has a row; rows a release has
  covered are removed. Debt blocks nothing: other work is still handed out.
- **Delegations:** every entry under "Active delegations" is still valid; delete the rest.
- **Decisions:** anything decided since the last audit has a row in `DECISIONS.md`; units a new
  decision binds have (or have an issue for) their one-line entry.
- **One home per fact:** a rule that appears in two files is deleted from all but `PROFILE.md`.
  Knowledge about a unit's code found in a handover note moves to that unit (an issue or a docs
  PR).
- **Profile fit:** does a recurring problem point at a profile choice (`references/profile.md`,
  "Changing the profile")? Propose one change to the owner.
  **Owner merge asks:** every ask since the last audit for the owner's leave to merge into a
  branch the profile's `Owner approves merges into:` does not name (the owner queue, your
  messages) is a finding: drop it from the queue, merge per `review-merge.md`, report how many.
- **App setting:** `auto_archive_on_pr_close` is off (`mcp__ccd_settings__get_settings`; on → ask
  the owner to turn it off).
- **Kit upgrade** (also when a kit release message arrives): when the SessionStart line
  `Coordinator kit <v>` says a newer one `is installed`, rotate at the next safe point
  (`handover.md`, then a replacement) at the next owner desktop turn; agents on the old kit
  rotate once their PR is merged.

## Done

Every finding is fixed, handed on, or waits on the owner, and every `unchecked` line was looked
at. Commit the ledger (`ledger-commit.sh`, the message starting `audit:`; the next audit counts
from it). Report in at most 8 lines: what was wrong, what you fixed, what needs the owner, and
the kit line (running kit, `Kit:`) when it changed.
