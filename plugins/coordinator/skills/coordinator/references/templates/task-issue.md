# Task issue body

The body of every task issue (procedure `ticket.md`). An agent starts from this text alone, so
write it for a reader who has not seen the conversation. Label: `task` plus `unit:<unit>` in a
single-repo project; add the milestone if the cadence uses one.

```markdown
## Goal
<What should be true afterwards, and why. Two to five lines.>

## Acceptance criteria
- [ ] <observable outcome>
- [ ] <observable outcome>

## Checks that prove it
<The unit's gate, plus anything specific: a test to add, a run to dispatch, a screen to open.
Say what evidence the PR must carry.>

## Scope
- In: <paths or areas>
- Out: <what not to touch or solve here>

Run: <light | standard | strong>/<effort>, <reason>

Draft: <required | not needed>   (UI units under the `ui-product` pack only; omit elsewhere. Where a draft is possible, write `ask owner` until the owner answers [Make draft] / [Skip draft])

Live proof: <PR | waiting>, <the run that proves it>   (only built on an outside integration; omit elsewhere)
Counts: a run of this PR's code against the real service, device or program (its vendor's own sandbox too, named): date, commit, call, what came back, no secrets.
Does not count: a mock, a recorded answer, an emulator of our own, a claim without the output.

## Spec   (only in a risk area of PROFILE section 6; omit elsewhere)
Risk area: <name from section 6>   (a later PR of an approved split: `Spec: #<first issue>`, and
nothing else here)
- Invariants: <numbered: what must stay true, and what must never happen, on every path: errors, retries, concurrency, old data>
- Split: <each PR in order, its issue, its estimated hand-written lines; one PR if it fits>
- Way back: <how to undo each PR once merged and once released, and what cannot be undone>
- Tests: <per invariant number, the test that fails when it breaks>

## Depends on
<Issue links, contract versions, an owner task. "Nothing" if so.>

## Notes
<Pointers: files to read first, decision ids, prior attempts and why they failed.>
```

Rules for the writer:

- One issue is one PR. If it needs two units, write two issues and link them.
- A contract or format change is its own issue and comes first.
- Acceptance criteria describe outcomes, not steps.
- A UI unit under the `ui-product` pack: the `Draft:` line is required. New screen, layout
  change, or multi-step flow → the owner is asked ([Make draft] → `Draft: required`, [Skip
  draft] → `Draft: not needed`, note "draft skipped by owner"); otherwise `Draft: not needed`
  (`packs/ui-product.md`, "A draft before the build", "Ask first").
- `Run:` is the coordinator's pick, effort `medium` unless the task says otherwise
  (`references/roles.md`, "Model and effort").
- Anything that needs the owner (a secret, a purchase, a device) is listed under "Depends
  on" and also in the owner queue of `COORDINATION.md`.
- Built on an outside integration: the `Live proof:` line and the two lines under it are required
  (`procedures/ticket.md`, "Live proof"). `waiting` adds what on: agent, owner, money, device or
  deploy. A paid run adds its price and `only after the comment "Live proof approved"`.
- A risk area: the Spec section is required, and the agent starts only after the coordinator's
  comment `Spec approved: <date>` (`procedures/ticket.md`, "Spec for a risk area").
