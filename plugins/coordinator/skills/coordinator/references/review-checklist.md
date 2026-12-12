# Review checklist (core)

Used by the Reviewer subagent and by the coordinator's own review. Report every defect found,
ranked high / medium / low, each with `file:line` and a concrete fix. Add the checklists of the
packs the project's profile lists (`packs/*.md`).

## Evidence
- The unit's gate is green, and you saw the evidence yourself: the CI run for this head
  commit, or the command output. A report that says "tests pass" is not evidence.
- Skipped tests are not green: the test count in the run matches what the change should run.
- Every check the gate does not cover is named, and either done or marked `UNVERIFIED`.
- The PR has the author's `Pack check:` line for each of the unit's packs
  (`templates/unit-brief.md` rule 4). It is a claim: go through the pack's list yourself. Missing:
  say so under "Unverified", no finding by itself.
- New claims in docs or comments ("matches the vendor output", "safe on existing data") have
  something behind them: a test, a run id, a citation.

## Correctness
- The issue's acceptance criteria are met, including edge cases: empty, large, concurrent,
  error paths.
- Tests exercise the behaviour and its failure paths, not only the happy path. A test that
  cannot fail is not a test.
- The tests would catch the bug: a fix has one that fails on the old code, new behaviour one that
  fails when its line is broken. Suspect: the thing under test is mocked, the expected value also
  comes out of the old code or is computed by the code itself, only "no error" is checked.
- No error is swallowed silently. At each `catch`, ignored result or exit status, default, fallback,
  retry and unawaited call in the diff ask who learns that it failed. Nobody, or the caller takes the
  failure for an empty or good result: a finding. One that may be ignored says why in the code.
- Migrations and format changes are reversible or safe on existing data.
- Blocking work (subprocess, network) has a timeout and does not run on an event loop.

## Scope
- The diff touches only the unit's ownership and the issue's scope.
- No unrelated refactors. No edits to another unit's files or to shared files the unit does
  not own.
- Size: the target is 400 hand-written lines (the profile's own limit and exclusions, if it has
  others). Above it the PR description says why it was not split; no reason is a finding. In a
  risk area a reason does not replace the split (`procedures/review-merge.md`, step 4).
- A contract between units changed only through its own issue, with the version bumped.

## Spec (a risk area only)
- The issue, or the one its `Spec:` line names, has the coordinator's `Spec approved: <date>` from
  before the work started and for the text that stands there now. An issue from before the project took
  this rule has none: no finding.
- The diff is the PR the split names. Each invariant it touches holds in the code, and its test
  is in the PR and would fail without the change. The way back still works.
- Where the code and the spec differ, one is wrong: a finding, also when the code looks better.

## Live proof (a change built on an outside integration)
- The issue has the `Live proof:` line. None: say so under "Unverified"; the coordinator sets it.
- `PR`: the PR shows the run as the issue's two lines ask, and the code it proves has not changed
  since that commit. A mock or a claim in its place is a finding.
- Paid: the comment `Live proof approved` on the issue is older than the run, and there was one run,
  the approved one, within its price. Otherwise a high finding.
- `waiting`: no finding by itself, but the PR says `UNVERIFIED: <the run>`, and nothing in it says
  the integration works.

## Safety
- No secrets in code, tests, fixtures, logs or error messages.
- Input from outside is validated at the boundary; file paths are confined to their roots; no
  shell or eval with outside input.
- Nothing in a test can reach real hardware, real customers, a paid service or production
  data.

## Docs and state
- The docs the change makes stale are updated in the same PR (the unit's own rules say which).
- What the author learned the hard way is in the unit's docs.
- The plan or roadmap item is ticked or adjusted.
