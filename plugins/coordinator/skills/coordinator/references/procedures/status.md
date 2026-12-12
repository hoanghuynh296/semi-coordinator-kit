# Procedure: Report status

`<plugin>` and `<session>` are given in the skill's SKILL.md ("Paths").

Give the owner a status in at most 10 lines.

1. Read `COORDINATION.md`, the units table of `coordination/PROFILE.md`, "Reviews due" and
   "Verification debt" in `coordination/ROADMAP.md`. A review past its date: do it yourself (`audit.md`, reviews due).
2. GitHub, compact queries only, per unit repo:
   `gh pr list --repo <repo> --json number,title,baseRefName,statusCheckRollup --jq '.[] | [.number,.baseRefName,.title,([.statusCheckRollup[]?.conclusion]|unique|join(","))] | @tsv'`
   and `gh issue list --repo <repo> --label task --state open --json number,title --jq '.[] | [.number,.title] | @tsv'`.
3. Contexts of the agent sessions (session tools, or `scripts/check-context.sh`).
4. Output, decisions first: what the owner must decide or do; then per unit one line
   (released, integration ahead by against its ceiling and its open release group, in progress, blocked on); PRs waiting
   for review; sessions at `SOFT` or `HARD`; verification debt count, and its rows that wait on
   the owner in one line;
   reviews done or due, one line. A review is an owner decision only when something should be
   dropped or redirected.
5. If the ledger disagrees with GitHub, fix the ledger and commit it (`ledger-commit.sh`).
