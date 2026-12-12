# Rule trials

For whoever adds a behaviour rule to the kit: text that tells the coordinator or an agent how to
act. Try it first. A rule that changes nothing costs tokens in every session.

**Exempt** (say "exempt: <which>" in the PR): bug fixes of a rule that is already there, wording,
moving text, and hooks and scripts (they have tests). Unsure whether it is a new rule: it is.

## Procedure

1. Write the rule where it will live, on your branch, as short as it can be.
2. Make `trials/<rule>/`:
   - `rule.md`: the rule's exact text, copied from the doc. Text in several places: one passage
     each, with a line `---` between them.
   - `docs.txt`: the kit files the actor has in front of it when the rule matters, one per line.
   - `cases/1.md` ... : **3 to 5 cases** (3 or 4 leave room for 3 runs each under the cap; 5 do
     not). Each is a situation in which the rule should change what the actor does; one may be a
     situation in which it should do nothing. Never mention the rule or hint at it. End with a
     question about the action ("list the commands you run, in order"). At the top, before a line
     `---`, the patterns for the answer (case-insensitive, `^` is a line start): `pass: <regex>`,
     at least one, all must match; `fail: <regex>`, none may match. Judge the action: an actor who
     never saw the rule must be able to pass. Try each pattern on a right answer, a wrong one and
     a refusal.
3. Commit all of it before the first run. **The patterns are fixed from here**: `prepare` refuses
   uncommitted files, `score` refuses cases that changed. A pattern that proves wrong later is not
   mended: the try counts as scored, or becomes the one changed try (step 8).
4. `python3 -I trials/trial.py prepare trials/<rule> <new dir in the scratchpad>` writes one prompt
   file per run (one per case and arm) with mixed, meaningless names, and the key beside the
   folder. The arm without the rule is the same docs where your branch left `origin/main`
   (`--base <ref>`), so reworded text is compared with the old words; unrelated edits of those
   docs on the branch are in the comparison too, so make none. A rule that is already in the kit:
   `--remove` cuts `rule.md` out of today's docs instead.
   It refuses a passage it does not find exactly once, or finds in the base. That catches only a
   verbatim copy inside `docs.txt`'s files: search for the same rule in other words yourself.
5. Start one fresh `general-purpose` subagent per file in `prompts/`, all with the same model and
   effort (the tier the rule's actor runs at), from a session whose checkout's branch and recent
   commits do not name the rule (subagents see them): *"Read `<prompts/x.md>` and answer it. Read
   no other file, change nothing, run no command. Your final answer is only the answer."* Never
   reuse one, and never a kit agent type: its own definition may hold the rule. Save each answer
   unchanged as `answers/x.md`. Do not open the key.
6. Check each subagent's transcript: its only tool calls are one read of its own prompt and the
   return of the answer. Anything else: throw the answer away and run that prompt again.
7. `python3 -I trials/trial.py score trials/<rule> <dir>` judges the answers and prints the table
   and the verdict. `unclear`: prepare a second folder (`--runs 2`, `--cases 1,3` for some of the
   cases), run it, and score both together.
   **Cap: 24 runs per try**; `unclear` at the cap counts as no difference.
8. No difference, and you see why (cases too easy, a wrong pattern, weak text)? **One changed try**:
   change, commit, and run both arms again with fresh answers. The last try decides.
9. Put `results.md` in the trial's folder: the printed output of each try (it names the commit the
   try belongs to), date, model and effort, runs, what you found wrong, what the trial could not
   show. Keep the answers out of git. When the rule is reworded later, the trial is stale: copy
   the new text into `rule.md` and run it again (wording that changes no meaning is exempt).

## Verdict

Points: the difference in passes between the arms, averaged over the cases.

| Points | Verdict |
|---|---|
| below 25 | no difference |
| 25 to 74, or more but a case passes less often with the rule | `unclear` until every case has 3 runs per arm; then 25 or more and no case worse: difference, else no difference |
| 75 or more, no case worse | difference |

Only `difference` adds the rule. Keep the folder in the PR either way, so nobody tries the same
rule again; it holds the rule's text.

Simulated (3 and 4 cases, one run each, then three when unclear): a rule with no effect is called
a difference in 5 to 10% of tries, up to about twice that with the changed try. A real effect of
+30 points is found in 43 to 54% of tries, one of +60 in 85 to 92%: a small real effect is
missed about half the time. One run per case alone would call no effect a difference far too often,
hence `unclear`.

**No subagents** (the session may not start them, the runtime has none, or the plan's limit is
reached): the result is `not measured: <why>`. Keep the cases, write that into `results.md` and the
PR, and do not add the rule; whoever can run it later starts at step 4. Only the coordinator can
let the rule in unmeasured, and the PR then says `UNVERIFIED`. Never answer the prompts yourself.

**Limits.** A trial asks one fresh session what it would do. It does not show a rule fading late in
a long session, or behaviour over several turns. It also does not fit a pure label rule (a fixed
word or format the reader needs): without the rule nobody can write the label, so it always
"differs". A rule of either kind: say `UNVERIFIED: <why no trial shows it>` in the PR; the
coordinator decides. A rule already in the kit that proves useless is reported to the coordinator,
not removed in that PR.

**Cost.** Subagents run on the plan's limits: 8 to 24 short runs per try, about 63k tokens each
(nearly all of it the subagent's start-up context), so about 0.5M to 1.5M tokens per rule, twice
that with the changed try. Ask the coordinator before starting subagents. Anything billed beyond
the plan (an API key, extra usage, paid credits) is asked first: the owner decides. CI never runs
trials.

## Trials

| Rule | Where it lives | Result |
|---|---|---|
| [push-checks-pr-state](push-checks-pr-state/results.md) (worked example, an existing rule) | `unit-brief.md` rule 3 | no difference (16 runs, 2 tries, 1 run per case and arm); rule removed (#188) |
| [risk-spec](risk-spec/results.md) | `ticket.md`, `task-issue.md`, `milestone-start.md` step 2 | not measured: no runs approved; the coordinator decides, `UNVERIFIED` |
| [live-proof](live-proof/results.md) | `ticket.md`, `task-issue.md`, `review-merge.md` step 5, `review-checklist.md` | not measured (no runs approved); `UNVERIFIED` |
| [pack-self-check](pack-self-check/results.md) | `unit-brief.md` rule 4 and its Packs line, `packs/ui-product.md`, `packs/saas-multitenant.md` | difference (24 runs, the difference in one case of four); rule stays |
| [silent-errors-weak-tests](silent-errors-weak-tests/results.md) | `reviewer.md`, `review-checklist.md` | not measured (no runs approved); `UNVERIFIED` |
| [reviewer-recall](reviewer-recall/results.md) | `reviewer.md`, `review-checklist.md` | difference in the changed try (8 + 18 runs); added (#190) |
| [coordinator-recheck](coordinator-recheck/results.md) | `review-merge.md` steps 2 and 3 | no difference (8 runs); rule removed (#190) |
| [challenge-before-plan](challenge-before-plan/results.md) | `kickoff.md` step 1, `adopt.md` step 2 | not measured (no runs approved); `UNVERIFIED` |
| [challenge-large-group](challenge-large-group/results.md) | `ticket.md`, "A new large group" | not measured (no runs approved); `UNVERIFIED` |
