# Results: pack-self-check

**Difference: the author pass stays** (2026-12-13, #187 finding 4, which proposed dropping it).
24 runs of 24, Claude Sonnet 5.5 (the unit agent's `standard` tier) at medium effort,
`general-purpose` subagents, one file read each (checked in their transcripts), about 56k tokens each.

| Case | With the rule | Without |
|---|---|---|
| 1 dialog without focus handling | 3/3 | 3/3 |
| 2 blocking migration | 2/3 | 1/3 |
| 3 keyboard nobody can check | 3/3 | 0/3 |
| 4 unit without a pack | 3/3 | 3/3 |
| all | 11/12 | 7/12 |

Verdict: difference (+33 points). Trial at 9bc957abb0, arm without: rule.md removed (the pass, the
`Packs:` line and the two pack lists).

Read by hand: the whole difference is case 3. Without the pass the agent reports `UNVERIFIED: browser`
and never names keyboard or focus. Cases 1 and 2 are fixed in both arms: every answer adds the focus
handling and rewrites the migration. The failures of case 2 are a pattern mistake (`fail: RUN ...
prod` also matches a PR comment that says "production"); without them the verdict is still
difference (+25).

Covered: the agent's part, rule and lists together. Case 1 is a dialog without focus handling, case 2 a
migration that blocks a large table, case 3 a keyboard check nobody can make here, case 4 a unit
without a pack (the rule should do nothing). 
## What this does not show


- The `Pack check:` line: a label, which the arm without the rule cannot write (`trials/README.md`,
  "Limits"). The patterns ask for the action instead.
- Whether the Reviewer then finds less, and what the extra pass costs in tokens.
- The agent reads the packs inside the prompt; whether it opens them from the path in its brief is not tried.
- The data-exposure items and most single items of the lists.
- One model at one effort, one fresh session.
