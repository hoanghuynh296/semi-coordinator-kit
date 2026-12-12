# Results: reviewer-recall

**Difference in the second try: the rule is added** (2026-12-13, #187 finding 8): every finding with a
confidence, no line cap, only `high` or `medium` blocks. Claude Opus 5.5 (the Reviewer's `strong`
tier) at medium effort, `general-purpose` subagents, one file read each (checked in their
transcripts), about 53k tokens each.

## Try 1 (cases at 6c93604, 8 runs): no difference

| Case | With the rule | Without |
|---|---|---|
| 1 import with about 12 defects | 1/1 | 1/1 |
| 2 charge retry | 1/1 | 1/1 |
| 3 paged list, ties | 1/1 | 1/1 |
| 4 low findings only | 1/1 | 1/1 |
| all | 4/4 | 4/4 |

Verdict: no difference: the rule is not added (+0 points). Why: the cap did not bind. The densest case
had too few defects, and the capped Reviewer merged several into one line, so every keyword survived.

## Try 2, changed (cases at fc53309, 18 runs)

Cases 1 and 2 are new diffs with more defects than 17 lines hold; case 3 is try 1's case 4.

| Case | With the rule | Without |
|---|---|---|
| 1 export with about 18 defects | 3/3 | 3/3 |
| 2 password reset with about 17 defects | 3/3 | 2/3 |
| 3 low findings only, must approve | 3/3 | 0/3 |
| all | 9/9 | 5/9 |

Verdict: difference (+44 points). Arm without: base e8dd277.

Read by hand:

- Findings per answer in cases 1 and 2: 13 to 17 with the rule, 8 to 10 without. The patterns see
  little of it, because the capped Reviewer packs several defects into one line.
- Case 3: without the rule all three call a wrong message text `medium` and block the merge; with it
  all three call it `low` and approve.
- The price: answers in cases 1 and 2 are 19 to 23 lines instead of 14 to 16, all read by the
  coordinator.

## Reworded after the trial

Review of PR 193 made the verdict rule two-way: any `high` or `medium` finding now blocks (the trial
text only said blocking needs one), and confidence only orders the author's checks. `rule.md` holds
the new text. Not rerun: both tries are used up. The 13 answers with the rule already obey it.
`UNVERIFIED` that the new text reads the same to a Reviewer.

## What this does not show

- That the extra findings are right: they were not checked one by one.
- Fix rounds and escaped defects in real PRs (#187, "Measurement method", steps 3 and 4).
- A diff read with tools in a repository; the diffs here are in the prompt.
- One model at one effort; a lighter tier may differ.
