# State files: what goes where

The ledger is a private git repo. Its layout is the same for every project:

```text
<ledger repo>/
  COORDINATION.md          live state only (budget: 80 lines)
  coordination/
    README.md              read order, units and repos to clone, anything needed to set up
    PROFILE.md             how this project runs (see profile.md); the owner's standing rules
    ROADMAP.md             goal, milestones if used, ordered backlog per unit, reviews due, verification debt
    DECISIONS.md           append-only decision log (C-xxx)
    next-cleared.md        appears on first use: merged PRs cleared without a Next message (next-clear.sh)
    handover/              one file per role, overwritten at each rotation (git keeps history)
    memory/                portable copy of the coordinator's memory files
    MOVE.md                optional: steps to continue on another machine
```

Where the ledger repo sits: in the project folder, beside the unit repos (`multi-repo` and
`single-repo` alike):

```text
<project folder>/          a plain folder, not a git repo
  <project>-coordination/  the ledger repo (single-repo: <repo>-coordination)
  <repo>/                  one clone per repo
```

The table in `coordination/README.md` names each unit's folder from the ledger, in backticks
(`../<repo>`). The SessionStart unit hint reads it: it fires in a checkout (or its
`.claude/worktrees/<name>`) beside the one ledger that names it so, or that is named
`<repo>-coordination`.

An older `multi-repo` ledger that is itself the workspace root (units git-ignored in
`products/<unit>/`, `init-ledger.sh --workspace`) keeps working; nothing has to move.

## One home per fact

| Fact | Home | Not in |
|---|---|---|
| What is true right now: per unit, what is released, what is in progress, what is blocked; what the owner must do next | `COORDINATION.md` | anywhere else |
| How we work: units, roles, flow, gates, limits, owner rules | `PROFILE.md` | the ledger, handovers, memory (memory may point here) |
| What comes next, in order; what is still unverified; which released groups are due a review | `ROADMAP.md`, each item linking to an issue | the ledger |
| Why something is so | `DECISIONS.md`; one line with the same id in each unit it binds | the ledger |
| What happened | git history and merged PRs | any ledger file |
| Knowledge about a unit's code (traps, commands that work, flaky tests) | that unit's own docs, in the PR that found it | handover notes |
| What is in flight in one session | `handover/<role>.md` | the ledger |
| How a machine is set up (paths, auth workarounds, session ids, work windows) | that machine's local memory or the agent brief | every ledger file |

## `COORDINATION.md` shape

Template: `templates/COORDINATION.md`. Sections, in order: header with `Updated:` date; one
table of units (released, integration ahead by with the open release group, in progress, blocked on); owner queue (what
only the owner can do, in order); active delegations with their expiry; open review points.

Rules:

- **Delete, do not append.** When an item is done, remove it. A merged PR needs no line.
- **A delegation expires.** "The owner delegated X for this session" must carry a date and is
  deleted when the session ends. A stale delegation reads as a standing permission.
- **Sessions are found by name**, never by id. Ids differ per machine.
- Commit and push the changes another session would need (a merge, a decision, a release, a
  session start or rotation, an owner answer) before the turn ends: at most one ledger commit
  per coordinator turn, batching all of that turn's changes (each commit re-reads and
re-lints the ledger, so fewer commits cost fewer tokens). A handover or rotation
  still commits before the session is replaced.

## `ROADMAP.md` shape

Template: `templates/ROADMAP.md`. The goal in two lines; milestones with exit criteria if the
cadence uses them; then, per unit, the ordered release groups, each headed
`Group <name> → vX.Y.Z (large|small)` and holding its issues (`#N title`, "blocked on" where
needed) and the verification debt that blocks it; then the verification debt list: every `UNVERIFIED` claim, with
what would verify it, its unit, since when, and what it waits on (agent, owner, money, device,
deploy). Rows that wait on `agent` go first in the unit's backlog, and other work is still handed out; rows that wait
on the owner are one line in the status report. The old form (What, Where, Verified by) stays valid.

A large group says `Why:` and `Measure:` under its heading. When it is released it leaves the
backlog as one row of "Reviews due" (group, why, measure or `none`, review date). The
coordinator reviews the row itself once its date has passed (`audit.md` step 3); it is then
deleted, or gets a later date. The owner is asked only to drop or redirect something. A ledger without the table stays valid.

A status dashboard reads this format directly, so it is the same in every ledger: phase = the first
group with an issue not yet merged, progress = merged issues / issues in all groups, both from the
issues' state on GitHub. For example:

```markdown
#### Group Phone filters → v0.11.0 (large)
1. acme/web#12 Filter by area code
```

A large group's target is a version; a small one may say `→ rides the next release` or the like. Each
issue is one numbered line starting `owner/repo#N` or `#N` (`DONE ` or `(blocked on: ...)` may come
first). Merged issues stay in the list until the group is released; do not move them into prose or
plain bullets. The lint only warns, so an older ledger stays valid.

An issue sits in exactly one group. An item without an issue is an idea, not backlog. Either create the issue or leave it under
"Ideas".

## `DECISIONS.md` shape

Template: `templates/DECISIONS.md`. One table row per decision: id, date, who decided (owner
or coordinator), which units it binds, the decision in one or two sentences. Never edit a
row's meaning; add a new row and mark the old one `superseded by C-xxx`.

When a decision binds a unit, that unit's next PR in the area adds a one-line entry with the
same id to the unit's own decision log, so that agents working only in that repo can resolve
the id.

## Handover notes

Template: `templates/handover.md`. One file per role (`handover/coordinator.md`,
`handover/<unit>.md`), overwritten each time. Written straight into the ledger repo, not
copied from somewhere else. Units in `per-issue` mode have no handover file.

## The ledger lint

`scripts/ledger-lint.sh <ledger-dir>` checks what a machine can check: required files, size
and line-length budgets, session ids and home paths, decision ids that are cited but not
defined (`<project>:C-NNN` points at another ledger and is allowed), decisions written as bullets,
a missing or old `Updated:` date, or one a day behind the last commit. Table rows are exempt from
the line-length budget. Finished work in `COORDINATION.md` (a line saying merged, released or done) is a
warning that lists those lines oldest first with each one's age in days: the line's last commit
(`git blame`; an uncommitted line is new), or the `Updated:` date outside git. A ledger can make
old finished work an error with `FINISHED_DAYS=<n>` in `.ledger-lint` (default 0, off): then a
list item older than n days fails, dated by its newest line. Never an error: prose, table rows,
the Owner queue, an item with "not" before the finished word, or one with a live marker after it
(waits, open, needs, until, check, `UNVERIFIED`, a `#ref`). A handover note over 150 lines or
10k characters (`HANDOVER_MAX_LINES`, `HANDOVER_MAX_CHARS`) is a warning: knowledge goes to the
unit's docs. A "Reviews due" row past its date, with a missing field or with an unreadable date is a
warning, never an error; so is a "Verification debt" row that has waited on `agent` for more than 14
days or has no readable `Since` (a table without both columns is not checked). Budgets are set in the environment or in `<ledger>/.ledger-lint` (`KEY=VALUE`). It exits nonzero on errors, and `install-guards.sh <ledger-repo>` installs a
pre-commit hook that runs a copy of it, so a broken ledger is not committed (re-run
`install-guards.sh` after upgrading the plugin; without python3 the hook warns and lets the commit through). Procedure `audit.md`
runs it together with the checks that need judgement and installs the hook where it is missing.

## Committing the ledger

Every ledger commit is one call:
`bash "<plugin>/scripts/ledger-commit.sh" <ledger-dir> "<message>" [path...]`. It runs the lint
(on errors it prints only the errors and commits nothing, exit 1), stages and commits only the
ledger paths: `COORDINATION.md` and `coordination/` under the ledger dir, plus each extra path
given (for example `handbook/` in the group ledger). Everything else in the checkout (product
code when the ledger sits in the product repo, another session's files) stays out and is
counted. Then `git pull --rebase --autostash`, push, and one line:
`ledger-commit: <sha> pushed to <upstream> (<n> file(s)[, <w> warning(s)][, <m> other change(s) left unstaged])`,
or `nothing to commit`, or `committed; not pushed: no upstream`. A rebase conflict is aborted and
the commit stays local (exit 3); a refused push exits 4. Same script and output on Claude Code
(Bash) and Antigravity (`run_command`). Do not chain lint, add, commit, pull and push by hand.

## Machine-local hook state

Outside the ledger, on each machine, in `~/.claude/coordinator/` (`$COORDINATOR_HOME`):
`sessions/` (registrations, `register.sh`), `state/<session>/` (per-session hook state),
`verdicts/` (Reviewer records, `reviewer-verdict.sh`) and `give-ups.log` (one line
`<UTC time> <guard> <session> <key>` per stop a Stop guard let through at its block cap; it
survives unregister and rotation; `scripts/give-ups.sh [YYYY-MM-DD]` counts them, `audit.md`
step 16). Only the hooks and the scripts write there, with the shell: the edit guard denies every
edit tool there, and on the installed kit, in a registered coordinator session (#153).
