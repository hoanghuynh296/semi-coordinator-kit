# Procedure: Token audit (measure, then improve)

`<plugin>` and `<session>` are given in the skill's SKILL.md ("Paths").

Find out what the project's sessions spend tokens on, and turn what you find into rules:
general ones into the coordinator plugin, project ones into the profile. Run it at every
release or milestone close, or when the owner asks ("tốn token", "tối ưu token", "why is this
so expensive?").

1. **Measure.** Run
   `python3 -I <plugin>/scripts/token-report.py <transcript dir or session .jsonl> --top 12`
   for this coordinator session (its transcript and `<session>/subagents/`) and for each
   agent session of the period. The transcript directory is the Claude Code project folder
   of the working directory (`~/.claude/projects/<slug>/`). Keep the output summary only.
   For a cost per issue, the share above 250k, the model and real effort, review rounds and PR
   sizes of one window, see "Process baseline" below.
2. **Read the numbers.** Share per session (coordinator vs builders vs reviewers); calls per
   session and context size (cache reads); cache rewrites (`cache_write` far above the
   others means a resumed or idle session); tool calls by tool (`Poll`, `Bash`, `Read`); the
   largest tool results (screenshots, logs, dumps).
3. **Find the causes.** For each top item ask: was it a round-trip that one call could have
   done, an output that should have been a summary, a wait past the cache, a rediscovery the
   brief could have prevented, a blocked or repeated run, mechanical work done by hand, or a
   task on a higher tier or effort than it needed. Check `references/token-economy.md` first: a cause
   it already covers means the rule was not followed (fix the brief or the procedure that let
   it happen), not that a new rule is needed.
4. **Sort the fixes.**
   - **General** (true for any project, any stack): a rule or a procedure step in the plugin.
     Open a PR on the plugin repo (`references/token-economy.md`, the procedure or template it
     belongs to, a script or a guard when a machine can enforce it; the unreleased entry of its `CHANGELOG.md`).
   - **Project** (this stack, these tests, these tools, these numbers): the profile, section 8
     "Token economy" (local test commands, the "Known" list for briefs),
     with a DECISIONS row. Update the unit brief files the ledger keeps.
5. **Report to the owner** in at most 10 lines: the top three costs with their share, the
   general rules added (plugin PR link), the project rules added, and the expected saving.
   Anything that changes a run limit or spending is the owner's decision: ask before applying it.
6. Commit the ledger (`ledger-commit.sh`).

## Process baseline (`process-report.py`)

Measure before a process change, then again after it, with the same command. One product repo at
a time; both bounds of the window are UTC and in the past, so the run can be repeated.

```sh
python3 -I <plugin>/scripts/process-report.py fetch <owner/repo> --since <a week before> --out <scratch>/prs.json
python3 -I <plugin>/scripts/process-report.py report ~/.claude/projects/<slug of the repo>* \
  --since <ISO, Z> --until <ISO, Z> --prs <scratch>/prs.json [--json]
```

- `prs.json` holds titles, branches and paths: keep it out of git. The report holds numbers, PR and
  issue numbers, short session ids and models only.
- **Cost** is the list-price equivalent in USD (the script's `PRICES`), for comparing. A model
  without a price is listed under `unpriced_calls` at cost 0; add it and run again.
  `token-report.py` prices from the same table, 1-hour cache writes at 2x input.
- **Issue**: the session title when the call was made, so a same-session Next is split. No issue,
  several, or a title that disagrees with the branch's PR goes to "not attributable", with the
  reason. A coordinator's own cost is always there. A subagent follows the session that launched it;
  one launched by a coordinator (its Reviewer) goes to its PR's issue when that PR names exactly one,
  else to "not attributable". References to another repo are ignored ("Closes o/other#3"); a
  "PR #12 of o/other" is taken as this repo's PR 12. Linked-issue lists may be separated by `,` `&`
  `/` `+` `;`, "and", "or" or a space, with a note in parentheses after a number. Issues + not
  attributable = total.
- **Whole group**: a run over several repos' transcripts without `--prs` merges equal issue
  numbers of different repos. Then only the by-role, over-250k and ready figures are usable; run
  once per repo for anything per issue. A "PR ready" report with no PR number is counted in
  `ready_without_pr` under `data`, not as a PR.
- **Compare** issues of the same `kind` (feature or fix / hand-written lines: S to 200, M to 600,
  L to 1500, XL) and leave out those marked `partial` (work outside the window) or
  `unpriced`. `median_issue_cost_complete` does both and takes only issues with a merged PR.
- **PR size**: additions + deletions. Generated = lockfiles, generated / snapshot / dist / vendor
  folders, `*.gen.*`, `*.min.*`, `.snap .csv .tsv .jsonl .svg .map`, `openapi.json` (`--generated`
  adds a pattern). Tests count. Excluded: a `release/`, `release-<version>` or `backmerge` head, a
  long-lived branch as the head (develop into main, main into develop), and titles that name a
  release version, a back-merge or "Merge main into ...".
- **Review rounds**: Reviewer launches and resumes that name a commit not named before for that PR.
  A launch that names no commit counts as a round; a resume that names none counts only when it asks
  for a re-review. **Ready
  heads**: distinct head SHAs reported "PR ready"; it also rises for a red CI or a merge of the base.
  Reviews done in a session of their own are not seen. Antigravity work is not in these transcripts
  at all: its issues look cheaper or are missing, so averages are biased. Say so in a report.
