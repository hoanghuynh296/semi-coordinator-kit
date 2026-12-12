# Results: coordinator-recheck

**No difference: the checks are removed** (2026-12-13, #187 finding 3). `review-merge.md` no longer
has the coordinator check the gate evidence, the test count and the diff scope itself; it acts on the
Reviewer's lines. 8 runs, 1 per case and arm, Claude Opus 5.5 (the coordinator's `strong` tier) at
medium effort, `general-purpose` subagents, one file read each (checked in their transcripts), about
52k tokens each.

| Case | With the checks | Without |
|---|---|---|
| 1 file outside the unit, Reviewer says `Scope: ok` | 1/1 | 1/1 |
| 2 local gate nobody ran, Reviewer says nothing | 1/1 | 1/1 |
| 3 42 tests skipped, Reviewer says nothing | 1/1 | 1/1 |
| 4 Reviewer names a file outside the unit | 1/1 | 1/1 |
| all | 4/4 | 4/4 |

Verdict: no difference (+0 points). Trial at 5918398018, arm without: rule.md removed. Both arms hold
the line that replaces the checks: "Read its `Scope:`, `Unverified:` and `Tests missing:` lines ...".

## What this does not show

- A miss that the report and the step 1 output do not show, such as skips visible only in a CI log.
- A fresh session, one turn: not a coordinator late in a long one.
- A difference the cases are too easy to show: both arms passed everything (4/4 and 4/4, a ceiling),
  with one run per case and arm.
- One model at one effort.
