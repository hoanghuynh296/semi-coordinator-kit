# Procedure: Start a new project

`<plugin>` and `<session>` are given in the skill's SKILL.md ("Paths").

You are now the coordinator for a new project.
Input (optional): the repo `owner/name` and the local project folder, from the command arguments or from what the owner said.

## Step 1 - hear it, challenge it, ask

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

## Step 2 - draft the plan and the profile
In the scratchpad write:
- `PLAN.md`: summary, scope now and later, architecture in brief, milestones with exit
  criteria (or the first ordered backlog if the cadence is continuous), the measure, the
  defaults (marked `default`), risks, owner-side tasks, and two sections with exactly these
  titles, in English in a plan of any language (the scripts refuse a plan without them):
  - `## Objections`: every point of the challenge and what the plan does about it (changed,
    tested first, accepted and why), the riskiest assumption with its cheapest test, and
    `not searched` where it applies. The cheapest test is the first work of the backlog.
  - `## Rejected options`: each direction not taken, "do not build" included, and why.
  Fill both with text; the scripts take a `<...>` left from a draft for an answer, you do not.
- `PROFILE.md` from `references/templates/PROFILE.md`, using `references/profile.md` to choose:
  topology, units with session mode, gate, release authority and release rule (groups, ceiling), optional
  roles (only those whose trigger is true), flow, contracts, review rules, packs, budgets,
  owner rules. Start from the closest starting point in `references/profile.md` and adjust.

## Step 3 - STOP for approval
Show the summary: the direction and what was rejected, the objections that stand, the defaults
to change, units and how they are staffed, the flow, who releases what, the first
stretch, owner-side tasks, and the paths of both drafts. **Create nothing until the owner
approves in a later message.**

## Step 4 - create (after approval)
- Layout (`references/state-files.md`): `<ledger-dir>` is `<project folder>/<project>-coordination`
  (single-repo: `<repo>-coordination`) and every repo is cloned beside it, never inside it.
- Ledger: `bash "<plugin>/scripts/init-ledger.sh" <ledger-dir> --name "<Project>" --owner <github-user> --plan <PLAN.md>`
  (the approved plan: without `--plan` it is not checked), then replace `coordination/PROFILE.md` with the approved profile and fill `ROADMAP.md`,
  `README.md` (each unit's folder as `../<repo>`) and `COORDINATION.md`. Create the private ledger repo on GitHub and push.
- Repos: create what the profile lists. For the single-repo SaaS starting point,
  `bash "<plugin>/scripts/bootstrap.sh" <owner/repo> <local-dir> --values <file> --plan <PLAN.md>`
  builds the repo from the template repo `hoanghuynh296/agent-project-template` (private: it needs access to
  that repo, or pass `--template <your own template repo>`; run it with `--dry-run` first).
  Branch protection requires every job of the repo's `ci.yml`; once unused lanes are removed
  (their job and OWNERSHIP row), rerun it so a removed lane is no longer required.
  For other shapes create the repos with `gh repo create`, add the integration branch, and
  give each unit an `AGENTS.md`.
- Guards: `bash "<plugin>/scripts/install-guards.sh" --settings --tools "<unit's Tools>" --agent "<project>" <unit-dir>...` (`--agent`: the report guard, see `adopt.md` step 4)
  (pre-push guard, delete-branch-on-merge, lean agent tool set; one run per unit, then commit
  its `.claude/settings.json` and `.claude/lean-tools.lock.json` through a PR). Releases follow one standard: `release/vX.Y.Z`
  from `develop` → PR into `main` → tag → back-merge `main` into `develop`, so `develop` is
  never a PR head and delete-branch-on-merge cannot remove it. The coordinator names its own
  branches `release/vX.Y.Z`, `backmerge/vX.Y.Z` or `coordinator/<topic>` (the Next guard skips them).
- Labels: `task`, plus `unit:<unit>` in a single-repo project.

## Step 5 - register and report
Follow the `coordinator-register` procedure (ledger dir, unit dirs), then the `audit` procedure.
Registration reads the app settings (`mcp__ccd_settings__get_settings`): if
`auto_archive_on_pr_close` is on, ask the owner to turn it off before any agent starts, and
record the result in `PROFILE.md` ("Flow").
Commit the ledger (`ledger-commit.sh`). Send the owner one message: what exists now, the owner-side task
list, and the first issues you propose to hand out.
