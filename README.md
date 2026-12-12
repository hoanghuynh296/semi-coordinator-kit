# semi-coordinator-kit

The source of the Claude Code plugin **`coordinator`** (published in the shared `semi`
marketplace, `hoanghuynh296/semi-plugins`): a reusable way to run a
software project with several Claude sessions, whatever the project's shape.

It has two layers:

- **Core principles**, the same for every project: one owner and one coordinator; state in
  files, not in sessions; work as issues with acceptance criteria; units that own their ground
  and meet at versioned contracts; independent review with evidence; releases by feature group with a safety ceiling;
  machine-enforced rules; lean messaging.
- **A project profile** (`coordination/PROFILE.md` in the project's ledger repo): how this
  project applies them. Nothing about the shape is assumed by the commands.

| The profile chooses | Examples |
|---|---|
| Topology | one repo split into lanes · several repos that feed each other · a mix |
| Units and how they are staffed | a standing session per unit · a fresh session per issue |
| Optional roles | Platform (shared files), QA (acceptance per milestone), Reviewer, one-off builder |
| Flow | integration and release branches, merge method, what a release is, milestones or a continuous backlog |
| Gates and limits | the exact command that must be green; how releases are grouped, and the safety ceiling on how far integration may run ahead |
| Authority | who releases each unit; what only the owner decides |
| Packs | `saas-multitenant`, `artifact-contracts`, `ui-product` |

Starting points for common shapes (a SaaS monorepo, a family of repos, one small repo, a
knowledge base, a library) are in the skill's `references/profile.md`.

## Install

```text
/plugin marketplace add hoanghuynh296/semi-plugins
/plugin install coordinator@semi
```

Or from a shell: `claude plugin marketplace add hoanghuynh296/semi-plugins`, then
`claude plugin install coordinator@semi`. This needs `hoanghuynh296/semi-plugins` to be public and to hold the
`coordinator` entry. The same marketplace carries the design plugin
(`design-system@semi`). Coming from the old `coordinator@coordinator-marketplace`:
[`CHANGELOG.md`](CHANGELOG.md), "Upgrade to 0.15.1" (then 0.15.2, 0.15.3). Restart the session (or run
`/reload-plugins`) after installing. Requirements: `gh` (authenticated for your own repos),
`git`, `python3`; `jq` is used when present.

### Antigravity

Antigravity reads the plugin from `~/.gemini/config/plugins/coordinator`. That must be a link to
a checkout of the latest **release tag**, never a working copy on a branch (a branch drifts:
until #55 the Mac mini ran a feature branch that lacked eight later commits). One script does
it:

```sh
bash plugins/coordinator/scripts/ag-install.sh            # clone to ~/.gemini/coordinator-kit (first run) or fetch, check out the newest tag, repoint the link
bash plugins/coordinator/scripts/ag-install.sh --check    # changes nothing: "ok" (exit 0) or "STALE" (exit 1) with what the link points at
```

It refuses a clone with local changes, a tag whose two manifests do not both give its version,
a real folder at the link (move it aside), a `--dir` whose `origin` is not `--repo`, and a `--dir`
in another git repo. A run that failed can simply be run again: the first run moves its clone into
place only after the checkout. The checkout the link pointed at before is left as it was. `--tag vX.Y.Z` installs an older release, `--dry-run` only says what it would do.
Start a new Antigravity conversation afterwards: hooks and the skill are read at its start.

### Changing the kit

A new behaviour rule is tried first, by the procedure in [`trials/README.md`](trials/README.md).

### Releasing the kit

1. Both manifests (`plugins/coordinator/plugin.json` for Antigravity,
   `plugins/coordinator/.claude-plugin/plugin.json` for Claude Code) get the new version
   (`structure-test.sh` fails when they differ); `CHANGELOG.md` names the release.
2. Tag `vX.Y.Z` on `main` and publish the GitHub release.
3. Precondition: `hoanghuynh296/semi-plugins` is public and holds the `coordinator` entry.
   Open a PR there that sets the `coordinator` entry's `ref` and
   `version` to the new tag. The release is done when that PR is merged and
   `claude plugin marketplace update semi` shows the new version.
4. On the Mac mini: `claude plugin marketplace update semi`, then
   `bash plugins/coordinator/scripts/ag-install.sh` and `ag-install.sh --check` (must say `ok`).
5. Send every project coordinator one message with the release's **Upgrade** list
   (`milestone-close.md` step 8). Each runs it with `audit-check.sh`'s kit check and rotates at the next
   safe point: a session learns it is behind from the line `Coordinator kit <v> runs here;
   <new> is installed` at its next start, resume or compaction, or on its next owner turn
   (`kit-notice.sh`).

## For the owner: you only talk

You never have to type a command or learn the kit's words. Say what you want in your own
language; the coordinator session picks the procedure and follows the standard.

### Starting

| Situation | What you do | What you say (examples) |
|---|---|---|
| A new project | Open a session in the desktop app in an empty folder | "I want to build ...", "Mình muốn làm một app ..." |
| A project that already exists | Open a session in its folder | "Set this project up so agents can work on it", "Áp quy trình coordinator vào dự án này" |
| A project already under the kit | Open a session in its ledger folder | Anything: "tình hình sao rồi?", "what's next?" The session recognises the ledger by itself |

For a new project tell the whole idea first. An independent subagent then argues against it (it
may say "do not build"), and the coordinator asks one round of cards: the direction (yours, a
smaller one, the opposite, or not at all), the first user, the scope, the measure of success. Then
it shows you a draft plan, with the objections, the rejected options and its defaults (budget, who
releases) for you to change, and a draft profile. Nothing is created until you approve them.
Bringing in an existing project works the same way for what you want next.

### While the project runs

| You say | The coordinator does |
|---|---|
| "We need X", "thêm tính năng ...", "fix ..." | writes a task issue with acceptance criteria and queues it for the right unit |
| "Go", "bắt đầu làm đi" | starts or briefs the agents for the next stretch of work |
| "What's going on?" | status in at most ten lines, your decisions first |
| "Is it good? Merge it" | reviews with evidence, runs the independent Reviewer on every PR head, merges only with its pass |
| "Release it", "chuẩn bị release" | verifies, writes release notes, releases, or hands the release to you |
| "I'm switching machines", "this chat is long" | writes the handover so a fresh session can continue |
| "Is everything in order?" | audits the ledger against GitHub and fixes drift |

### Where you are needed

Everything else runs without you. The coordinator stops and waits only for:

1. **Approving the plan and the profile** at the start.
2. **Owner-side tasks**: accounts, secrets, payment details, devices, sample data.
3. **Real decisions**: scope, priorities, anything your profile marks as yours.
4. **Money**: every choice that costs money, with its price.
5. **Starting agent sessions**: they can only be started in a turn you began from the
   desktop app, so the coordinator asks you to say "go" there.
6. **Releases of the units your profile gives you**, with the release notes in front of you.
   Merges are not asked about unless your profile's `Owner approves merges into:` names the
   branch (default none: the coordinator merges on green CI and a passed review).
7. **Checks only a human can do** (a real device, a real customer flow). Skipped ones are
   listed as `UNVERIFIED` in the release notes.

Questions arrive batched in one message. You get no status pings; silence means work is
going on, and "what's going on?" always gets an answer.

## The ledger

A private git repo with the same layout in every project:

```text
COORDINATION.md            live state only (80-line budget)
coordination/
  README.md                read order, units and repos, set-up notes
  PROFILE.md               how this project runs; the owner's standing rules
  ROADMAP.md               ordered backlog per unit (issue links), verification debt
  DECISIONS.md             append-only decision log (C-xxx)
  handover/<role>.md       what a session had in flight
  memory/                  portable copy of the coordinator's memory
```

Each kind of fact has one home. History is git and merged PRs, never the ledger. A project
folder holds the unit repos with the ledger repo beside them (`<project>-coordination`).

## Commands (optional shortcuts)

Each command runs the same procedure the skill picks from plain language
(`skills/coordinator/references/procedures/`).

| Command | What it does |
|---|---|
| `/coordinator:kickoff` | hear the idea → challenge it → cards → draft plan and profile → owner approval → create ledger, repos, guards → register |
| `/coordinator:adopt` | existing project: challenge what comes next, propose a profile, create or migrate the ledger |
| `/coordinator:coordinator-register <ledger> [unit...]` | register this session as coordinator (edit guard, SessionStart reminder) |
| `/coordinator:ticket <unit> <goal>` | one task issue with acceptance criteria; adds it to the unit's backlog |
| `/coordinator:review-merge <repo>#<PR>` | gate evidence, scope, Reviewer on every head, manual checks, merge per the profile |
| `/coordinator:milestone-start <name>` | issues contract-first, ordered backlog, agents started or briefed in one owner turn |
| `/coordinator:milestone-close <name>` | verify, clear verification debt, release notes, release by whoever the profile names |
| `/coordinator:handover [unit]` | handover note in the ledger, replacement proposal |
| `/coordinator:status` | concise status from the ledger and GitHub |
| `/coordinator:audit` | ledger lint, drift against GitHub, release groups and ceilings, idle units, stale delegations |

Also included: the `coordinator` skill (principles, profile guide, workflow, roles, state
files, review checklist, pitfalls, packs, templates) and two agents: `coordinator:reviewer`
(read-only) and `coordinator:oneoff-builder` (own worktree, own branch, own PR).

## Mechanical guards

| Guard | What it stops |
|---|---|
| Edit guard (PreToolUse hook) | a registered coordinator editing anything inside a unit except the planning files the profile allows. Understands several units, also when they sit inside the ledger folder. `register.sh --allow <glob>` sets the allowed files; `--no-guard` switches it off for projects whose profile lets the coordinator write code. On Claude Code a `coordinator:oneoff-builder` subagent may write inside its own worktree `<unit>/.claude/worktrees/builder-<name>/`; on Antigravity, whose hook input names no subagent, builders still need `--no-guard` |
| Merge reminder (PostToolUse hook on Bash) | a registered coordinator forgetting, after `gh pr merge <N>`, to tell the author what is next or to archive a `per-issue` agent's session. It looks up only a plain `gh pr merge` whose repo is certain (a PR URL, `-R` / `GH_REPO=` prefix, or only harmless commands beside it; `echo gh pr merge 9` does not count), confirms each PR with `gh pr view` (one 20 s deadline for all; `--auto` included, since a ready PR merges at once) and records `owner/repo#N` as "pending Next" only when it is MERGED (state in `~/.claude/coordinator/state/<session>/`); when gh cannot answer, or the merge has any other shape (`bash -c`, `if`, `$(...)`, `env`, ...), it only reminds |
| Next sent (PostToolUse hook on `SendMessage` and `send_message`) | clears a PR when any message the coordinator sends holds `PR #N merged` (or `PR owner/repo#N merged`, needed when N is pending in two repos) and a `Next:` line, whatever the recipient |
| CI watch reminder (UserPromptSubmit hook, and PostToolUse on `ReadNotifications` / `FetchInboxMessage`) | a registered coordinator receiving "PR ready" and forgetting to start the background CI watch: it is reminded in that turn, with a ready-to-run `ci-watch.sh` command for each PR link in the message. A reminder, never a block; without python3, or when its reader crashes, "PR ready" anywhere in the text is enough (fail open) |
| Next guard (Stop hook) | a coordinator ending its turn while a merged PR's author has not been told `PR #N merged. Next: ...`: the stop is blocked with the PRs and the message format; at most 3 blocks per turn, then a warning. `scripts/next-clear.sh <session> <owner/repo#N> "<reason>"` clears a PR whose author cannot be messaged, logging the reason to the ledger's `coordination/next-cleared.md` |
| Rotation guard (UserPromptSubmit and Stop hooks; Antigravity: PreInvocation and Stop) | a coordinator working on past its thresholds. It measures the registered coordinator's own context from its transcript (`check-context.sh --role coordinator --profile <ledger> --porcelain`: PROFILE Budgets, else 250k / 450k), with no tool call and no output below soft. Past soft every owner turn gets one line, `Coordinator at <k>k / soft <s>k: rotate now (procedure handover.md, then a replacement)`, which also says to wait for background subagents still running. Past hard the end of an owner-started turn is blocked until `coordination/handover/coordinator.md` is committed in this session (on Remote Control the coordinator also makes the rotation the first Owner queue item; only the handover lifts the block). Let through: a merge in flight (pending Next, or a background `ci-watch.sh`) once with the reminder (not on Antigravity, which has no turn id); running subagents after one block that names them, so the turn can end and wait for their reports; turns the owner did not start; at most 3 blocks per turn. Fails open (no python3, no transcript, unreadable profile, a failed transcript scan, any error) |
| Report guard (agent-side Stop hook; Antigravity: Stop via `ag-chain.sh`) | an agent ending its turn while its branch's open PR head was never reported. On in a unit clone after `install-guards.sh --agent <project>` (`git config coordinator.reportTo "Coordinator: <project>"`), and only in an agent session of that coordinator: a user message of the transcript (never a CLAUDE.md / AGENTS.md attachment or a tool result) holds the brief's line `Your coordinator is the session **Coordinator: <project>**`, or the session has sent a report. Never in a registered coordinator, never on `main`, `master`, `develop`, `release/*`, `backmerge/*` or the clone's `coordinator.protectedBranches`. When `gh` finds an open PR for the branch (10 s deadline) and no message of this session covers its head, the stop is blocked: send `PR ready: #<n> <head>, CI <state>` to the coordinator and post it as a PR comment. Covered: a `PR ready:` naming the head SHA, or a `blocked:` / `Draft ready:` / `handover` report sent while that head was the pushed one (`report-sent.sh`, PostToolUse on `SendMessage` / `send_message`, records each report with the pushed head). No gh call once the last report names the local HEAD and it is pushed. At most 3 blocks per turn; fails open (no gh, gh error or timeout, no transcript); `COORDINATOR_REPORT_GUARD=off` switches it off |
| Stall notice (`stall-notice.sh` on UserPromptSubmit; Antigravity PreInvocation via `ag-chain.sh`) | a unit worker that stalled with work not on the remote and nobody noticing. In a registered coordinator with unit dirs, at most every 15 minutes (`COORDINATOR_STALL_EVERY`), it runs `scripts/stall-check.sh --quiet --ledger <ledger>` over them (8 s deadline) and passes on its lines: `ASK` (send the worker ONE message) and, 30 minutes after an unanswered ask, `OWNER` (one Owner queue line). Local git and the reports `report-sent.sh` records (now with the worktree); no network; silent otherwise; fails open; `COORDINATOR_STALL_CHECK=off` switches it off |
| Kit notice (SessionStart line; `kit-notice.sh` on UserPromptSubmit, Antigravity PreInvocation via `ag-chain.sh`) | a session running an older kit than the one installed for its runtime. SessionStart ends its message with `Coordinator kit <v>.` and records the version the session runs (Claude Code: `CLAUDE_PLUGIN_ROOT`; Antigravity: the first start, since `ag-install.sh` rewrites the manifest in place). When Claude Code's `installed_plugins.json` or Antigravity's plugin link holds a newer one: `Coordinator kit <v> runs here; <new> is installed: rotate this session at the next safe point (...)`, once per newer version, at a start, resume, compaction or owner turn. No network; silent in sessions SessionStart does not speak to; fails open |
| Bare numbers (`bare-refs.sh` on Stop and UserPromptSubmit; Claude Code only) | an issue or PR number in a message to the owner that does not say which it is: counted at the end of a registered coordinator's turn, one reminder line at the next prompt. Never blocks |
| Reviewer verdict (SubagentStop hook, Claude Code only) | a merge without an independent review: `reviewer-verdict.sh` stores a `coordinator:reviewer` `Verdict: APPROVE` for the exact `PR:` and `Head:` it names, in `~/.claude/coordinator/verdicts/`, read from its `SubagentHandback` in a registered coordinator session; `merge-pr.sh` refuses without one (back-merges and releases exempt by content). Nothing else writes a record; Antigravity has none, so its owner merges in the GitHub UI |
| `scripts/ledger-lint.sh <ledger>` | a ledger out of shape: missing files, over the size budget, session ids or home paths, decision ids cited but not defined, leftover placeholders; in the commit's own files, an oversized handover note or finished work left in the ledger. Warns on a stale date, on history in the live ledger, on an undated delegation |
| `scripts/pre-push-guard.sh` (git pre-push hook) | pushing to a branch whose pull request is already merged or closed; optional local protection of release branches |
| `scripts/install-guards.sh [--settings] [--tools "<groups>"] [--agent <project>] <repo>...` | installs the pre-push guard in each clone; `--agent` turns on the report guard; `--settings` turns on delete-branch-on-merge on GitHub; `--tools` merges the lean agent tool set (every optional group of `scripts/agent-tools.json` not listed is turned off) into the repo's `.claude/settings.json` |

Runtimes: what each one enforces is listed in `references/runtimes.md` and pinned by
`tests/parity-test.sh` (every hook gets an Antigravity payload and must give its answer or its
documented silence). Claude Code runs the rotation guard from `hooks/hooks.json` (UserPromptSubmit and
Stop, next to the CI watch reminder and the Next guard). Antigravity runs one command per event,
so its `hooks.json` runs `hooks/ag-chain.sh`, which feeds the same input to each hook and merges
the answers (PreInvocation: the CI watch reminder, the rotation line, the kit notice and the stall notice as `injectSteps`; Stop:
the first block of the Next guard, the rotation guard or the report guard wins; PostToolUse on `send_message`: `ag-chain.sh post` runs the Next-sent hook and `report-sent.sh`). Antigravity transcripts carry no
turn origin and no background tasks: every turn counts as the owner's, none as running a
subagent, "this session" starts at the registration time, and a merge in flight is not let
through (no turn id to limit it to one turn; the 3-block cap still applies). Where the hooks do not run at all,
`coordinator-register.md` step 9 has the coordinator run `check-context.sh --role coordinator`
once per owner turn.

Limits: the edit guard covers the edit tools only; a shell redirection is not blocked. The
pre-push guard fails open when `gh` cannot reach the repo. A forked session gets a new session
id and must register again.

## Scripts

| Script | Purpose |
|---|---|
| `init-ledger.sh <dir> [--name] [--owner] [--workspace] [--plan FILE]` | write the standard ledger layout from the templates; never overwrites. `--plan`: refuses a plan `plan-check.sh` refuses, before anything is created; without it (adoption, re-run) nothing is checked |
| `plan-check.sh <PLAN.md>` | refuses (exit 1, one line naming the file and the missing section) a plan without a non-empty "Objections" and a non-empty "Rejected options" section; headings at any level and in any case, not in code blocks or comments. It checks only that they exist, not their quality |
| `ledger-lint.sh [dir]` | see above; budgets in the environment or in `<dir>/.ledger-lint` |
| `ledger-commit.sh <ledger> "<message>" [path...]` | every ledger commit in one call: lint (errors only, nothing committed, exit 1), stage and commit only `COORDINATION.md`, `coordination/` and the extra paths (other changes stay unstaged and are counted), `pull --rebase --autostash`, push, one line `ledger-commit: <sha> pushed to <upstream> (<n> file(s))`. Rebase conflict: aborted, commit kept local (3); refused push (4); no upstream: commit only |
| `install-guards.sh`, `pre-push-guard.sh` | see above |
| `next-clear.sh <session> <owner/repo#N> <reason>` | clear a merged PR the Stop hook waits on, when its author cannot get the Next message; the reason is appended to `coordination/next-cleared.md` in the ledger. `--list` shows what is pending; `--handover` prints it and drops the session's state (written into the handover note); `--add <owner/repo#N>...` lets the replacement take it over |
| `merge-pr.sh <owner/repo> <N> <head sha> [--session] [--ledger] [--next] [--per-issue <name> --repo-dir <clone>] [--owner-approved]` | the mechanical part of review-merge in one call, at most 6 lines: refuses (exit 1, no merge) when the PR is not open, the head moved, CI is red, pending or absent (absent is accepted only for a repo on the profile's `Repos without PR CI:` line, read with `--ledger`, when GitHub has no workflow run for the head; the first line then says `no CI (profile)`), or the base is a branch the profile's `Owner approves merges into:` names and `--owner-approved` is not given; merges with the profile method, `--delete-branch`, `--match-head-commit`; closes linked issues off the default branch; records the pending Next for the Stop guard (heads `release/*`, `backmerge/*`, `coordinator/*` exempt); prints the exact `PR #<n> merged. Next: ...` line, and for a per-issue author the session to archive and its worktree removed (`prune-worktrees.sh`) |
| `ci-watch.sh <owner/repo> <N> [<sha>]`, `ci-watch.sh <owner/repo> --run <run-id>` | watch a PR's CI (or one workflow run) until it ends and print one line: `green` (exit 0), `red: <checks> <link>` (1, at the first failure), `error` (2), `stale-head` when the head is not or no longer the reported SHA (3), `timeout` (4, `CI_WATCH_DEADLINE`, default 90 min), `no-checks` (5, `CI_WATCH_NOCHECKS`, default 15 min), not open (6). Green needs at least one passed check and every Actions run behind the checks completed with success; `--run` needs `success` with a job that ran (a failed `continue-on-error` job is red, also in a successful run). On red it first prints the failed job / step and the last 30 log lines. A proven infra failure (only a post step failed, or cancelled after every step) of a `pull_request` run on the reported `<sha>`, first attempt, is rerun once; every other one is red, labelled `[infra, not rerun: <why>]`; `--run` never reruns. The coordinator runs it with `run_in_background` on every "PR ready": its exit wakes the coordinator when CI ends |
| `stall-check.sh <unit dir>... [--ledger <dir>] [--minutes N] [--quiet] [--dry-run]` | worker stall check (run by `audit-check.sh`): per work-branch worktree with uncommitted or unpushed work, no work (files, index, HEAD) and no report (`report-sent.sh`) for N minutes (default 30), and with `--ledger` the branch's leading number an open issue (not `PR #N`, not a run of numbers before `merged`, not `then #N`) in its own unit's "In progress" cell (unit = the repo's folder or origin name, or the PROFILE.md "Repo / path" cell, in the ledger or `coordination/`: owner/repo or paths relative to the ledger); untracked symlinks are no work: `ASK` the first time, `OWNER` 30 minutes after an unanswered ask, then `ESCALATED`; `WAITING` in between. Remembered in `~/.claude/coordinator/stall/`, cleared once the worker works or reports. Read-only on the repos, no network |
| `audit-check.sh <ledger> <unit>... [--sessions <file>] [--apply] \| --list` | the mechanical checks of the audit in one call (procedure `audit.md`): prints only findings, each with what to do, and `unchecked` for what it could not look at |
| `ag-install.sh [--tag vX.Y.Z] [--dir] [--link] [--dry-run] \| --check` | point Antigravity at a release: a clone checked out at the newest (or the given) tag, `~/.gemini/config/plugins/coordinator` linked to it; `--check` reports `ok` or `STALE` and changes nothing (see "Antigravity" above) |
| `register.sh <session> <ledger> [unit...] [--allow glob]... [--allow-none] [--no-guard]` | register or `--unregister` a coordinator session |
| `prune-worktrees.sh <root>... (--sessions <file> \| --no-session-check) [--apply] [--min-age-hours N] [--discard <glob>]...` | remove finished agent worktrees (`.claude/worktrees/*`) under the roots: only a registered, unlocked worktree with no change for N hours (default 6; `.git`, `node_modules`, `.venv`, `.next` do not count, the last two unless they hold a nested `.git`), a clean `git status` (or only changes matching `--discard`), HEAD in a remote branch, and (`--sessions`: the `list_sessions` JSON) no live session in it or on its branch and no open PR for its branch (`gh`; a failed lookup keeps it). `git worktree remove`, branches kept, stray folders reported and kept; prints the space freed. Dry run unless `--apply` |
| `check-context.sh [--role coordinator\|agent] [--profile PROFILE.md\|ledger] [--soft N] [--hard N] [--window N] [--porcelain] [session...]` | context size per session from its transcript, with the threshold it used and a level: `334k / soft 250k: SOFT`. `ok`, `SOFT` (finish the current issue, then rotate) or `HARD` (rotate now). Role: a session titled `Coordinator: …` is a coordinator (soft 250k, hard 450k), any other an agent (250k / 400k); `--role` (or `--coordinator`) sets it for all. `--profile` reads the thresholds from the ledger's PROFILE Budgets (values it does not give keep the defaults). `SOFT_AT`, `HARD_AT` (agents only), then `--soft`, `--hard` (everyone) win over both. `--window` / `CONTEXT_WINDOW` caps soft at 50% and hard at 75% of the context window; one run per model group. `--porcelain`: `<session> <tokens> <soft> <hard> <level>` per session, for scripts |
| `token-report.py <transcript dir \| session.jsonl> [--top N] [--json]` | where a session and its subagents spent tokens: calls, input, cache writes (1-hour ones apart) and reads, output, cost from `process-report.py`'s one price table, tool calls by tool, largest tool results; read-only (procedure `token-audit.md`) |
| `process-report.py fetch \| report ...` | one window of one product repo: cost per issue (or not attributable, with the reason), share above 250k, model and real effort per session, review rounds and hand-written size per PR; numbers and ids only (`procedures/token-audit.md`, "Process baseline") |
| `bootstrap.sh <owner/repo> <dir> ...` | the single-repo SaaS starting point: repo from a template (default `hoanghuynh296/agent-project-template`, which is private: pass `--template <your repo>`), placeholders, `develop`, labels, ledger, branch protection that requires the jobs of the new repo's `ci.yml` (the template's lane jobs, which always report; `--check` adds more; rerun after removing a lane). Creating a project needs `--plan`, checked by `plan-check.sh` before anything is created; a re-run with no plan or the plan the project already has is not checked. `--ledger-only` creates just the ledger; `--dry-run` prints every action |

## Layout

```text
plugins/coordinator/
  .claude-plugin/plugin.json
  skills/coordinator/SKILL.md
  skills/token-audit/SKILL.md
  skills/coordinator/references/{principles,profile,workflow,sessions,runtimes,roles,state-files,review-checklist,pitfalls,token-economy}.md
  skills/coordinator/references/procedures/*.md            (one per command; the skill routes to them)
  skills/coordinator/references/packs/{saas-multitenant,artifact-contracts,ui-product}.md
  skills/coordinator/references/templates/*.md
  commands/*.md
  agents/{reviewer,oneoff-builder}.md
  hooks/hooks.json, hooks/{lib,coordinator-guard,session-start,kit-notice,merge-reminder,next-sent,next-guard,ci-watch-reminder,rotation-guard,reviewer-verdict,ag-chain,bare-refs}.sh
  scripts/{ag-install,init-ledger,ledger-lint,ledger-commit,merge-pr,install-guards,pre-push-guard,register,check-context,next-clear,ci-watch,prune-worktrees,plan-check,bootstrap}.sh
tests/{hooks,parity,ag-install,ci-watch,merge-pr,reviewer-verdict,ledger-lint,ledger-commit,pre-push-guard,structure,plan-check,bootstrap,exec-bits,check-context,prune-worktrees,rotation-guard,rule-trial,bare-refs}-test.sh
trials/README.md, trials/trial.py, trials/<rule>/            (rule trials; not part of the plugin)
.github/workflows/tests.yml
```

## Tests

```sh
bash tests/hooks-test.sh           # edit guard, SessionStart (kit line), merge/Next/Stop hooks, CI watch reminder, jq and python3 paths, multi-unit workspace
bash tests/bare-refs-test.sh       # bare issue / PR numbers: every bare form and ignored context, the one reminder, fail-open, Antigravity
bash tests/parity-test.sh          # every hook with an Antigravity payload: one line of JSON, its answer or documented silence; both hooks.json name the same hooks
bash tests/ag-install-test.sh      # ag-install.sh against a local origin: newest tag, --tag, a new release, --check ok / STALE, refusals, --dry-run
bash tests/ci-watch-test.sh        # ci-watch.sh with a fake gh: green, red, stale and moved head, no checks, timeout, errors, --run, infra and the one rerun, log excerpt
bash tests/merge-pr-test.sh        # merge-pr.sh with a fake gh: refusals, Reviewer verdict and release rules, flags, issue close, pending Next + Stop guard, exempt heads, worktree
bash tests/reviewer-verdict-test.sh # the SubagentStop hook writes a record only from a coordinator:reviewer APPROVE with PR and full head
bash tests/merge-guard-test.sh     # merge guard: segments, quoted text and heredocs, unparseable, shells, gh api GET / writes / graphql, MCP tools, guard=off, subagents, no python3, Antigravity
bash tests/ledger-lint-test.sh     # every lint rule; a fresh ledger passes
bash tests/ledger-commit-test.sh   # ledger-commit.sh against a local bare origin: push, rebase, conflict, refused push, lint errors, hook, product files left out, extra paths
bash tests/token-report-test.sh    # token-report.py on a fixture session with a subagent
bash tests/process-report-test.sh  # process-report.py on fixtures: multi-issue session, streamed and forked duplicates, effort change, missing usage, rounds, PR sizes, window
bash tests/pre-push-guard-test.sh  # merged, closed and open PRs with a fake gh; install-guards
bash tests/bootstrap-test.sh [template-dir]   # full bootstrap against local bare repos and a fake gh; required checks
bash tests/plan-check-test.sh      # plan-check.sh headings, code blocks, empty sections; init-ledger.sh --plan: refused, accepted, no plan
bash tests/structure-test.sh       # commands, procedures and the skill agree; listing text fits the cap; key rules present
bash tests/exec-bits-test.sh       # every plugin *.sh is executable in git
bash tests/agent-tools-test.sh     # install-guards --tools: merge, idempotent, groups back on, refusals, catalog spares core tools
bash tests/check-context-test.sh   # ok / SOFT / HARD levels, roles, PROFILE Budgets, env and args, window cap, --porcelain
bash tests/rotation-guard-test.sh  # rotation guard: ok / soft / hard, Budgets, owner turns, subagents, merges in flight, handover and owner-queue escapes, fail-open, Antigravity, ag-chain
bash tests/prune-worktrees-test.sh # dirty, unpushed, live, open PR, young, locked, stray kept; clean pushed old removed; --discard
bash tests/stall-check-test.sh     # stall check: at risk, active, reported, ledger row, ASK -> OWNER -> ESCALATED and reset, protected branches, group root, --dry-run; report-sent worktree; stall notice on Claude Code
bash tests/rule-trial-test.sh       # trial.py: arms from the base or by removal, refusals, verdicts, tries and cap; the example's patterns; every trial has its parts, its cases and a results file
bash tests/report-guard-test.sh    # agent report guard: opt-in, coordinator / owner (AGENTS.md attachments) / unregistered silent, integration and release branches, head SHA rule, pushed head, blocked / handover / draft, new head, cap, fail-open, Antigravity, ag-chain stop and post
```

Gate for a kit PR: CI `tests` green (`.github/workflows/tests.yml` runs every `tests/*-test.sh`
on each PR and push to `main`, on a GitHub-hosted macOS runner). CI has no checkout of the private
agent-project-template, so `bootstrap-test.sh` runs there against a minimal template with the same
lane jobs; run it locally with the template path when a change touches `bootstrap.sh`.

## Changes

The change history and each release's **Upgrade** items are in
[`CHANGELOG.md`](CHANGELOG.md).
