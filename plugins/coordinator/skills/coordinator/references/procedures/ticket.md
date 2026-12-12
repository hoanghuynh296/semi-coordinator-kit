# Procedure: Write one task issue

`<plugin>` and `<session>` are given in the skill's SKILL.md ("Paths").

Create one task issue for the unit and goal that were given.

## A new large group: short challenge first
Only when step 3 will start a new **large** group; never for a small or urgent issue, a further
issue of an existing group, or a group from a plan whose "Objections" already cover it. Once per
group, before step 1:
- One fresh subagent gets the goal in the owner's words and the brief of `kickoff.md` 1b, with at
  most **one** point per angle.
- It concludes "build": ask nothing, go on. It prefers another direction: one card, direction
  only (as asked, smaller, opposite, do not build; cards or text as in `kickoff.md` 1c), no second
  round. The owner is not in this turn: put the question into the owner queue and create nothing.
- Going on: the group's first issue gets "Objections" and "Rejected options" in its Notes.
  "Do not build": one `DECISIONS.md` row with the reason, no issue, no group.

## Steps
1. From `coordination/PROFILE.md` take the unit's repo, what it owns and its gate. If the goal
   needs two units, write two issues and link them. If it changes a contract between units,
   the contract issue comes first and the others say "depends on #<n>".
2. Write the body from `references/templates/task-issue.md` into a scratchpad file: goal,
   acceptance criteria as observable outcomes, the checks that prove it (the unit's gate plus
   anything specific), scope in and out, the `Run:` line (`references/roles.md`, "Model and effort"; your
   pick, no owner question), dependencies, notes. Write for a reader who has not
   seen this conversation. For a unit under the `ui-product` pack, set the `Draft:` line:
   a copy, bug, spacing or token fix, a design-system sync, or a change that follows an
   approved draft → `Draft: not needed` (rule-based, not asked). A new screen, a layout change,
   or a multi-step flow: do not decide alone; write `Draft: ask owner` and ask [Make draft] /
   [Skip draft] (in the profile's owner language) before the agent starts (`packs/ui-product.md`, "Ask first"); the
   answer sets `required` / `not needed`. Built on an outside
   integration: the `Live proof:` line ("Live proof" below).
3. **Group and size.** Place the issue in a release group of the unit in `ROADMAP.md`, or start
   a new group (name, target version). Size it: **large** (changes UI or an API, a breaking or
   visible change for apps, or apps must act) is its own group, never mixed into another, with its `Why:` and `Measure:` (or `none`) under the heading;
   **small** (fix, docs, internal refactor, additive) rides with the open group it belongs to
   or a patch batch group; an **urgent** fix (broken build in an app, security, data loss,
   production regression) goes first and is released as a patch at once. Then check the
   safety ceiling (`COORDINATION.md` "Integration ahead by" against the profile's "Release"
   column; default 2 weeks or 15 PRs). Past it, only verification, fix, test, docs and
   group-completing issues may be handed out; a new feature issue is still created, in its
   own group after the release item.
4. Create it:
   `gh issue create --repo <repo> --title "<title>" --label task --body-file <file>`
   (add `--label unit:<unit>` in a single-repo project, and `--milestone <Mn>` when the cadence
   uses milestones).
5. Add `<owner/repo>#<n> <title>` under its group, at the right position, in
   `coordination/ROADMAP.md`. Anything it needs from the owner also goes into the owner queue
   in `COORDINATION.md`. Commit the ledger (`ledger-commit.sh`).
6. Reply with the issue link only. Hand it to the agent in your next batched message to that
   unit, not as a separate ping.

## Spec for a risk area

Only for an issue that touches a risk area the profile lists in section 6 ("Reviewer mandatory
for", with the areas of its packs). There is no other list; unsure whether it touches one: it
does. Any other issue skips this section.

- In step 2 write the template's Spec section yourself, from the code and the contracts, short
  enough to read in two minutes: invariants, split, way back, tests.
- Split: one issue is one PR, so each PR of the split is its own issue, created now. The first
  holds the spec for all of them; the others say `Spec: #<first issue>` and need no second
  approval. Order: contract or migration first, then logic, then UI. Plan each PR
  at or under 400 hand-written lines (the profile's own size limit and exclusions, if it has
  others).
- After step 5, before you reply: have the Reviewer approve it (`milestone-start.md` step 2,
  "Specs"). However the issue is handed out (a start, a pending start, a builder, `Next: #<m>`),
  it goes out only with the comment `Spec approved: <date>` on the issue that holds the spec.
  Do it now, so that no agent waits.
- Changing an approved spec's invariants, split, way back or tests ends the approval: the
  Reviewer reads the change first. An agent that finds the spec wrong, or that its work touches
  a risk area nobody saw, reports `decision needed`; you fix or write the spec.

## Live proof

Only for an issue whose result depends on how something outside the project answers: a vendor's
API or webhook, a device, another program's output. Not for a library, or another unit of the
project (its contract covers it). Unsure: it is one. Any other issue skips this section.

- `PR`: the agent can make the run before the merge, so the evidence is in the PR. The default.
- `waiting`: it cannot, because the run needs the owner, money, a device or a deploy, or a later
  issue's PR (name it; waits on `agent`). Not for saving time. The work goes on without it.
- Paid (each use is billed, also from credit; unsure: paid): the line names **one** smallest run
  and its price and starts as `waiting`, on money; the question goes into the owner queue. On the
  owner's yes comment `Live proof approved: <date>, <run>, <price>` and make the line `PR` if the
  PR is still open, else the debt row waits on `agent`. Nobody makes the run before that comment; a second run is asked again.
- The run touches no real customer and no production data, and is never part of the test suite or CI.
- Only you change the line. An agent that cannot make the run reports `decision needed`.
