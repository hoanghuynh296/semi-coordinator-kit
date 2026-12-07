# {{PROJECT_NAME}}: roadmap

What comes next, in order. An item is backlog only when it has an issue; everything else is
under "Ideas". The coordinator keeps at least the next two items per unit as issues, each placed in a group.

## Goal

<Two lines: what the project is for and what "done for now" means.>

## Milestones

<Only for milestone cadence. Otherwise delete this section.>

| Milestone | Content | Exit criteria (how we know) | State |
|---|---|---|---|
| <M1> | <what> | <observable outcome> | <planned, running, closed> |

## Backlog per unit: release groups (ordered)

Each group is one theme with a target version; a group is released when all its issues are
merged and its verification debt is cleared. Large = own group; small rides with an open
group or a patch batch group.

A status dashboard reads these headings and numbered lines (progress = merged issues / issues in
all groups, from GitHub), so keep the shape; a merged issue stays in its group's list, never moved
into prose. `ledger-lint.sh` warns on other shapes. Example:

    #### Group Phone filters → v0.11.0 (large)
    1. acme/web#12 Filter by area code

### <unit>

#### Group <name> → v<X.Y.Z> (large|small)
Why: <large only: the reason it exists>. Measure: <how it will be judged, or none>
Blocked by debt: <verification debt rows that must clear first, or nothing>
1. <owner/repo#N title> <(blocked on: ...)>
2. <owner/repo#N title>

#### Group <next name> → v<X.Y.Z> (large|small)
1. <owner/repo#N title>

## Reviews due

Released large groups, to be looked at again: did it do what it was for? Added at release,
reviewed by the coordinator, then deleted, or gets a later date. Measure may be `none`; review date is YYYY-MM-DD.

| Group | Why | Measure | Review date |
|---|---|---|---|
| <unit>: <group> v<X.Y.Z> | <why it exists> | <how it is judged, or none> | <YYYY-MM-DD> |

## Verification debt

Every claim merged as `UNVERIFIED`, with what would verify it. Cleared at release.
Since is YYYY-MM-DD. Waits on: agent, owner, money, device or deploy. `agent` rows go first in the unit's backlog.

| What | Where | Verified by | Unit | Since | Waits on |
|---|---|---|---|---|---|
| <claim> | <PR or file> | <the check that would settle it; who can run it> | <unit> | <YYYY-MM-DD> | <agent, owner, money, device or deploy> |

## Release notes draft

Added to as PRs merge, so the release does not start from a blank page. Per unit, one line per
user-visible change (PR link). Cleared at release.

- <unit>: <change> (<owner/repo#N>)

## Ideas (no issue yet)

- <idea>

## Open questions for the owner

1. <question, with what it blocks>
