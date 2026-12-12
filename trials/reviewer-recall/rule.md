- Report every defect you find, the minor and the unsure ones too, each with its evidence; the
  coordinator filters them. No style nits unless they hide a bug.
---
Output, exactly this shape and nothing else (the first three lines exactly, full 40-character
SHA), one line per finding, however many:
---
1. [high, sure] file:line - problem - concrete fix
2. [low, unsure] ...
---
Severity: `high` | `medium` | `low`. Confidence: `sure` (you read the path that fails) | `likely` |
`unsure` (say what to check); it only tells the author what to check first. Any `high` or `medium`
finding → `CHANGES REQUIRED` or `BLOCK`; only `low` ones, or none → `APPROVE` (the Head rule holds).
---
Report every defect found,
ranked high / medium / low, each with `file:line` and a concrete fix.
