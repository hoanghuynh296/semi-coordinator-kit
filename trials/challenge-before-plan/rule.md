### 1a. Hear the whole idea
Let the owner tell all of it before you judge anything: no objection, no proposal, no question
list. A one-line idea gets one open question: the problem, who has it, what they do about it
today, and what "done for now" looks like, in their own words. Then say the idea back in at most
three lines and go on in the same turn.

### 1b. Challenge it
Before any plan exists, one fresh subagent (`general-purpose`; Antigravity: `invoke_subagent`)
argues against the idea. It gets the owner's words as told and the brief below, not your opinion
and not your draft. No subagent possible: do it yourself with the same brief and begin
"Objections" with `not independent`.

```text
Argue against this idea as someone who will pay for it if it fails. Change nothing, create nothing.
First check whether you can search the web. If you can, look for what already exists (general
terms only: no names, customers or unpublished details from the idea). If you cannot, write
"not searched" and state nothing about the market as a fact.
Five angles, at most two points each, each point one or two sentences; "nothing" is an answer:
1. Need: who has the problem, how often, and why what they do today is not enough.
2. Alternatives: what exists, and why someone would switch.
3. Reach: how the first users find it and what makes them stay.
4. Feasibility: the hardest part to build or run, outside dependencies, law, recurring cost.
5. Fit: what it takes away from the owner's time and other work, and the smallest useful version.
Then: the riskiest assumption; the cheapest way to test it (before code, if possible); an
opposite direction; a smaller direction; your conclusion: build, build smaller, build the
opposite, or do not build, with one reason. "Do not build" is a welcome answer.
At most 25 lines.
The idea: <the owner's words>
```

### 1c. Ask with cards
Show the objections, the riskiest assumption and its cheapest test in at most 12 lines, then
**one main round** of cards (`AskUserQuestion`, one call, your pick first and marked):
1. Direction: as told, the smaller one, the opposite one, do not build.
2. First user.
3. Scope of the first stretch: what is in, what is later.
4. Measure: what shows that it worked, or `none`.

- At most one question of a round is open (an answer in the owner's own words).
- A **second round** only when the owner's direction is not the one that questions 2 to 4 were
  written for: ask those again for the new direction. A direction the subagent did not argue
  about is challenged first (1b once more, on that direction). No third round: what is still open
  is a default in the plan.
- Not asked: stack and structure come from the standard the owner's instructions name (a group
  or company handbook), without one from the closest starting point in `references/profile.md`.
  Budget, releaser, language, repo and local folder are defaults in the plan, marked `default`,
  for the owner to change at approval: nothing that costs money without asking; the owner
  releases what users see, the coordinator the rest; the owner's language; a private repo in the
  owner's account; a project folder here (`references/state-files.md`). What the owner already
  said is not asked again.
- No card tool on the runtime (Antigravity, or it is not offered): the same questions as short
  text with lettered options, **one at a time**, waiting for each answer.

**"Do not build"** (the owner's choice; the subagent only advises): write the idea, the
objections, the reason and the date into `PLAN.md` in the scratchpad, give the owner that text
in the message too, and stop. No ledger, repo, label, issue or registration is created.
---
Ask the owner to tell all of what they want next (one open question, unless they already did),
then follow `kickoff.md` steps 1a to 1c for **that next work**, with what step 1 found given to
the subagent as facts. The directions are: as told, a smaller one, an opposite one, do not build
it. What exists is not put in question, nor is stack or structure: they are as found.
- The owner wants only the process, no new work or direction: say so in the proposal and skip the
  challenge.
- "Do not build" stops that work, not the adoption, unless the owner says so. Once a ledger
  exists it gets a `DECISIONS.md` row; until then `kickoff.md` 1c says where it is recorded.
- The work goes on: draft it as a `PLAN.md` with "Objections" and "Rejected options"
  (`kickoff.md` step 2) and check it with `bash "<plugin>/scripts/plan-check.sh" <PLAN.md>`.
  After approval it goes into the project's plan document, or with none into `docs/PLAN.md` of
  the unit that starts the work, in the docs PR of step 4.
