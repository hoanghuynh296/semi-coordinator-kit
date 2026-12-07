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
(`design-system@semi`). Coming from the old `coordinator@coordinator-marketplace`: README
"Changes", "Upgrade to 0.15.1" (then 0.15.2, 0.15.3). Restart the session (or run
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
   (`structure-test.sh` fails when they differ); README "Changes" names the release.
2. Tag `vX.Y.Z` on `main` and publish the GitHub release.
3. Precondition: `hoanghuynh296/semi-plugins` is public and holds the `coordinator` entry.
   Open a PR there that sets the `coordinator` entry's `ref` and
   `version` to the new tag. The release is done when that PR is merged and
   `claude plugin marketplace update semi` shows the new version.
4. On the Mac mini: `claude plugin marketplace update semi`, then
   `bash plugins/coordinator/scripts/ag-install.sh` and `ag-install.sh --check` (must say `ok`).
5. Send every project coordinator one message with the release's **Upgrade** list
   (`milestone-close.md` step 8). Each runs it with `audit.md` step 14 and rotates at the next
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

Each kind of fact has one home. History is git and merged PRs, never the ledger. In a
multi-repo project the ledger repo is the workspace root and unit repos sit in `products/`
(git-ignored); in a single-repo project it is a sibling folder `<repo>-coordination`.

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
| Reviewer verdict (SubagentStop hook, Claude Code only) | a merge without an independent review: `reviewer-verdict.sh` stores a `coordinator:reviewer` `Verdict: APPROVE` for the exact `PR:` and `Head:` it names, in `~/.claude/coordinator/verdicts/`, read from its `SubagentHandback` in a registered coordinator session; `merge-pr.sh` refuses without one (back-merges and releases exempt by content). Nothing else writes a record; Antigravity has none, so its owner merges in the GitHub UI |
| `scripts/ledger-lint.sh <ledger>` | a ledger out of shape: missing files, over the size budget, session ids or home paths, decision ids cited but not defined, leftover placeholders. Warns on a stale date, on history in the live ledger, on an undated delegation |
| `scripts/pre-push-guard.sh` (git pre-push hook) | pushing to a branch whose pull request is already merged or closed; optional local protection of release branches |
| `scripts/install-guards.sh [--settings] [--tools "<groups>"] [--agent <project>] <repo>...` | installs the pre-push guard in each clone; `--agent` turns on the report guard; `--settings` turns on delete-branch-on-merge on GitHub; `--tools` merges the lean agent tool set (every optional group of `scripts/agent-tools.json` not listed is turned off) into the repo's `.claude/settings.json` |

Runtimes: what each one enforces is listed in SKILL.md "Two runtimes" and pinned by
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
| `stall-check.sh <unit dir>... [--ledger <dir>] [--minutes N] [--quiet] [--dry-run]` | worker stall check (`audit.md` step 15): per work-branch worktree with uncommitted or unpushed work, no work (files, index, HEAD) and no report (`report-sent.sh`) for N minutes (default 30), and with `--ledger` the branch's leading number an open issue (not `PR #N`, not a run of numbers before `merged`, not `then #N`) in its own unit's "In progress" cell (unit = the repo's folder or origin name, or the PROFILE.md "Repo / path" cell, in the ledger or `coordination/`: owner/repo or paths relative to the ledger); untracked symlinks are no work: `ASK` the first time, `OWNER` 30 minutes after an unanswered ask, then `ESCALATED`; `WAITING` in between. Remembered in `~/.claude/coordinator/stall/`, cleared once the worker works or reports. Read-only on the repos, no network |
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
  skills/coordinator/references/{principles,profile,workflow,sessions,roles,state-files,review-checklist,pitfalls,token-economy}.md
  skills/coordinator/references/procedures/*.md            (one per command; the skill routes to them)
  skills/coordinator/references/packs/{saas-multitenant,artifact-contracts,ui-product}.md
  skills/coordinator/references/templates/*.md
  commands/*.md
  agents/{reviewer,oneoff-builder}.md
  hooks/hooks.json, hooks/{lib,coordinator-guard,session-start,kit-notice,merge-reminder,next-sent,next-guard,ci-watch-reminder,rotation-guard,reviewer-verdict,ag-chain}.sh
  scripts/{ag-install,init-ledger,ledger-lint,ledger-commit,merge-pr,install-guards,pre-push-guard,register,check-context,next-clear,ci-watch,prune-worktrees,plan-check,bootstrap}.sh
tests/{hooks,parity,ag-install,ci-watch,merge-pr,reviewer-verdict,ledger-lint,ledger-commit,pre-push-guard,structure,plan-check,bootstrap,exec-bits,check-context,prune-worktrees,rotation-guard,rule-trial}-test.sh
trials/README.md, trials/trial.py, trials/<rule>/            (rule trials; not part of the plugin)
.github/workflows/tests.yml
```

## Tests

```sh
bash tests/hooks-test.sh           # edit guard, SessionStart (kit line), merge/Next/Stop hooks, CI watch reminder, jq and python3 paths, multi-unit workspace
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

- **0.17.0** (not released yet):
  - The profile holds choices only (#146). The `PROFILE.md` template says kit defaults apply and
    copies none of them. `ledger-lint.sh` no longer counts a `<...>` inside a longer code span or
    quoted text (`Context: <k tokens>`) as a field to fill; `<...>` alone or in plain text still is.
    **Upgrade (each project, optional):** a profile may delete what only repeats a kit default
    (`references/profile.md`): in Units, the release-group, Tools and session-name/reporting
    paragraphs; the Reviewer and One-off builder rows; in Flow, the session-archive and
    same-session lines and the `release/vX.Y.Z` recipe; in Review, "on every PR and every new
    head"; in Budgets, default thresholds, same-session cap, delegation, report length, ledger
    size, no-ack and token-audit lines; the Deploy defaults (who deploys, rollback, `Deploy-only`);
    the spending rule. Keep every line that differs from the default, and the lines scripts read:
    `Merge method:`, `Owner approves merges into:`, `Repos without PR CI:`. Re-run
    `install-guards.sh <ledger-dir>` (the pre-commit hook runs a copy of the lint).
- **0.16.1** (2026-12-07): a patch release: a repo without PR CI can be merged (#164). Before,
  `merge-pr.sh` refused a PR with no checks and the merge guard denied a direct merge, so only the
  owner could merge, in the GitHub UI.
  - The profile line `- Repos without PR CI: owner/a, owner/b.` (section 4; default `none`) names
    them; only the owner decides it (a `DECISIONS.md` row). `merge-pr.sh --ledger` merges a listed
    repo with no checks only when GitHub has no workflow run for the head; any run or an
    unreadable answer refuses. Failed and pending checks, the head, the owner-approved base and the
    Reviewer pass are checked as before. The first output line says `no CI (profile)`. For a listed
    repo the coordinator runs the unit's full gate on the head instead of a CI watch
    (`review-merge.md` step 2). The refusal no longer suggests merging by hand.
  - Known limit: a status-based CI outside GitHub Actions that has not reported yet is not seen.
    What the runs API shows for runs waiting for approval or failing at startup is `UNVERIFIED`.
    Way back: remove the profile line.
  - **Upgrade to 0.16.1 (each machine, from 0.16.0; projects: only for a repo without PR CI).**
    `claude plugin marketplace update semi` (Antigravity: `ag-install.sh`), then rotate running
    coordinator sessions. A repo without PR CI: ask the owner; on a yes, log it in `DECISIONS.md`
    and write the line in `PROFILE.md` section 4.
- **0.16.0** (2026-12-07): merges go through `merge-pr.sh` and need the Reviewer on every head,
  guards are harder to switch off, and a coordinator costs less per turn.
  - Cheaper coordinator turns (#154). A registered coordinator's start-up read is fixed and short:
    `COORDINATION.md`, its handover note, `PROFILE.md` (the SessionStart hook says so; `ROADMAP.md`,
    `DECISIONS.md`, `README.md` only when a step needs them). Past soft, the rotation guard's line
    adds "rotate rather than resume" when the last call is older than the prompt cache (5 min, or
    1 h when the session writes 1-hour cache); a reminder, never a block. Agents put non-urgent
    notes into their next report instead of a message of their own. `token-report.py` prices from
    `process-report.py`'s one table (1-hour cache writes at 2x input) and reports `cost` and
    `cw_1h` instead of the old `units` weights. The hook overrides the read order in an existing
    ledger's README.
  - `oneoff-builder` ends after its report (#141): `disallowedTools: Monitor` and `maxTurns: 200`
    (a partial report, or one without PR link and SHA, means resume the builder, no review or
    merge); no background commands or timers (a draft's dev server excepted), no waiting, no repeated report; local tests are the affected ones, CI runs the rest.
  - A registered coordinator merges only with `merge-pr.sh` (#152). The PreToolUse hook
    `merge-guard.sh` denies `gh pr merge` in any form, `gh api` writes to `pulls/<n>/merge` and
    GraphQL merge calls (also inside `bash -c`, `sh -c`, `eval`, `$(...)` and a shell reading a
    pipe), `mcp__ccd_pr__set_auto_merge` unless `enabled` is false, and MCP `merge_pull_request`
    tools. Quoted text and heredoc bodies are not denied. The shell reader is now shared with
    `merge-reminder.sh` through `lib.sh`. Known gaps: a graphql mutation read from a file, a
    command name from a variable or quoted apart, `gh alias`, a script file other than
    `merge-pr.sh`, curl to the API, `git push` to the base branch, `COORDINATOR_GH` or
    `--owner-approved` misuse, the web UI; with neither jq nor python3 the hook cannot read its
    input and allows. Way back: remove the `merge-guard.sh` entry from both `hooks.json` files.
  - The Reviewer on every PR and every new head; `merge-pr.sh` refuses without its pass (#149).
    The SubagentStop hook `reviewer-verdict.sh` writes the record, never the coordinator: only in
    a registered coordinator session, for agent type `coordinator:reviewer`, from the message of
    its last `SubagentHandback` call in `agent_transcript_path` (Claude Code sends no
    `last_assistant_message`; that field, then the last assistant text, are the fallbacks; tool
    results never count), when it starts `Verdict: APPROVE` (fences and bold ignored) with one
    `PR:` and one full `Head:` line, to `~/.claude/coordinator/verdicts/<owner>__<repo>__<n>__<head>`.
    A skipped output leaves a reason line, naming PR and head, that `merge-pr.sh` prints. A new
    head has no record; `--owner-approved` does not replace one. Exempt by content only: a
    `backmerge/*` into the integration branch whose compare with the default branch is
    `identical` or `behind`; a `release/*` into the default branch whose every commit (compare
    with the default branch, at most 250) belongs to a merged PR with a pass, an exempt
    back-merge, or changes only `CHANGELOG.md`, `VERSION` or the `version` field of
    `package*.json`. Otherwise, or when that cannot be read, they need their own pass. Review size
    thresholds, the by-hand `gh pr merge` fallback and the coordinator's own check of fix commits
    are gone; a fix round re-reviews the fix range, a lower tier allowed. The author may answer an
    out-of-scope finding with a reason; the Reviewer runs again. Known gaps: Antigravity has no
    SubagentStop, so no record and `merge-pr.sh` refuses there (the owner merges in the GitHub
    UI); any session can write a record file with a shell command. Way back: revert; verdict files
    are left and are harmless.
  - No edit tool switches a coordinator's guards off (#153). The edit guard denies first, on real
    paths compared in lower case: `~/.claude/coordinator/**` (all sessions, the give-up log
    included), `${CLAUDE_CONFIG_DIR:-~/.claude}/plugins/installed_plugins.json`,
    `plugins/cache/**/coordinator/**`, `plugins/marketplaces/**` and the Antigravity plugin link
    `~/.gemini/config/plugins/coordinator`; the rest of `~/.claude` stays writable. next-guard,
    rotation-guard and report-guard append one line to `~/.claude/coordinator/give-ups.log` when
    they let a stop through at their cap (once per turn); `scripts/give-ups.sh [YYYY-MM-DD]`
    counts them and `audit.md` step 16 reports them. Known gaps: shell writes,
    `register.sh --no-guard` / `--unregister`, `settings.json` (`disableAllHooks`,
    `enabledPlugins`). Way back: revert; the log file is left and is harmless.
  - The coordinator's default soft threshold is 250k, was 300k (#142); a profile's own number
    still wins. Past soft it is still only reminded, never blocked; hard (450k) is unchanged.
    Way back: revert.
  - `ledger-lint.sh` warns (exit 0) on `ROADMAP.md` release groups a status dashboard cannot read:
    a heading not in the `#### Group <name> → vX.Y.Z (large|small)` shape, a group without a
    numbered line, a numbered line not starting `owner/repo#N` or `#N` (#139, PR #140). Merged
    issues stay in their group until its release.
  - A unit's local gate may run tests in parallel; tests marked serial run after, never skipped
    (#137, PR #138).
  - Reference files no longer contradict each other: one issue per agent, writing work follows the
    delegation split, the merge notice goes before the archive (#143, PR #155).
  - **Upgrade to 0.16.0 (each machine, then each project; from 0.15.3).** In this order:
    1. Each machine: `claude plugin marketplace update semi`. Antigravity: run
       `bash plugins/coordinator/scripts/ag-install.sh`, then `ag-install.sh --check` must say `ok`.
    2. Each ledger: a coordinator soft of 300k in `PROFILE.md` Budgets becomes 250k, unless the
       owner chose 300k.
    3. Each ledger: run `ledger-lint.sh` and reshape the `ROADMAP.md` release groups it warns about.
    4. Rotate every running coordinator session: it keeps the old hooks until it restarts.
    5. From then on a coordinator merges only with `merge-pr.sh`, and every PR needs a Reviewer
       pass for its current head, whatever its size (size limits in a profile no longer apply).
       Run the Reviewer on every PR that is already open.
    6. First release after the upgrade: PRs merged before it have no record, and records stay on
       the machine that ran the Reviewer. Run the Reviewer again on those merged PRs, or the owner
       merges that release in the GitHub UI. On Antigravity no record is written, so the owner
       always merges in the GitHub UI there.
    7. Each project: set `Kit: 0.16.0` in `COORDINATION.md` (`audit.md` step 14).
- **0.15.3** (2026-12-06): a patch release: UI drafts are reviewed live (#132, PR #133). The agent
  runs the draft on its worktree dev server with a fictional seeded account and ends with the
  buttons [Gửi ảnh] / [Duyệt]; screenshots are sent only on [Gửi ảnh] or when the owner is away.
  - Before a frontend task starts, the coordinator asks the owner [Làm nháp] / [Bỏ qua nháp];
    skipping means no draft phase (#134, PR #136).
  - **Upgrade to 0.15.3 (each machine, from 0.15.2; projects: nothing to do).** Installs through
    `coordinator@semi` update with `claude plugin marketplace update semi`.
- **0.15.2** (2026-12-06): a patch release: the kit's own marketplace file is gone (#130).
  `.claude-plugin/marketplace.json` (the old `coordinator-marketplace`) is removed; the only
  marketplace is `semi` in `hoanghuynh296/semi-plugins`. `plugin.json` files stay. The manifest
  test no longer reads the file; the 0.15.1 shared-marketplace checks are unchanged.
  - **Upgrade to 0.15.2 (each machine, from 0.15.1; projects: nothing to do).** Installs through
    `coordinator@semi` update with `claude plugin marketplace update semi`. A machine still on
    `coordinator@coordinator-marketplace` follows the 0.15.1 upgrade list (it can no longer update
    through the old name).
- **0.15.1** (2026-12-05): a patch release: one shared marketplace and the renamed repo (#127).
  The repo is now `hoanghuynh296/semi-coordinator-kit` (GitHub redirects the old name). The plugin
  is published in the shared marketplace `hoanghuynh296/semi-plugins` (name `semi`) as
  `coordinator@semi`, next to the design plugin `design-system@semi` (before: `semi-design@semi-marketplace`).
  The kit works with either marketplace installed while machines move.
  - The kit's own install is found as `coordinator@<any marketplace>`: the SessionStart kit line
    and `kit-notice.sh` read every `coordinator@*` entry of the installed plugins list, and with
    both marketplaces installed the newest version wins (tests for the old name, `semi` and both).
  - The lean tool group `semi-design` turns the design plugin off under both keys,
    `semi-design@semi-marketplace` and `design-system@semi`.
  - `ag-install.sh` defaults to `https://github.com/hoanghuynh296/semi-coordinator-kit.git`; a
    clone made from the old URL counts as the same repo, so `--check` and a re-run keep working.
  - Both manifests, `audit.md`, `milestone-close.md`, the `DECISIONS.md` template and the
    SessionStart ledger hint name the new repo. Releasing: after the tag, a PR in
    `hoanghuynh296/semi-plugins` sets the `coordinator` entry's `ref` and `version`; the release is
    done when it is merged and `claude plugin marketplace update semi` shows it
    (`milestone-close.md` step 8, README "Releasing the kit").
  - the kit's own marketplace file (the old `coordinator-marketplace`) stays in this release
    for installs that still update through it; a later release removes it.
  - **Upgrade to 0.15.1 (each machine, from 0.15.0; projects: nothing to do).** Precondition:
    `hoanghuynh296/semi-plugins` is public and holds the `coordinator` entry.
    1. Close every coordinator and agent session first, or restart every one of them right after
       step 4: while both plugins are installed every hook runs twice, and the uninstall may
       remove the cache folder a running session uses as its plugin root (its guards then stop
       silently).
    2. `claude plugin marketplace add hoanghuynh296/semi-plugins` (or `/plugin marketplace add
       hoanghuynh296/semi-plugins`).
    3. `claude plugin install coordinator@semi`.
    4. `claude plugin uninstall coordinator@coordinator-marketplace`.
    5. `claude plugin marketplace remove coordinator-marketplace`.
    6. Antigravity: re-run `bash plugins/coordinator/scripts/ag-install.sh`, then
       `ag-install.sh --check` must say `ok`.
    7. Start the sessions again (sessions not restarted in step 1: restart them now).
- **0.15.0** (2026-12-01): a minor release, the release group "Group Process phase 2": a plan
  must have objections before a project is created, a risk-area issue gets a Spec the Reviewer
  approves, work on outside integrations carries a `Live proof:` line, agents check their packs
  before "PR ready", the ledger tracks reviews due and verification debt by unit, age and who it
  waits on, and a new behaviour rule is tried before it is added. To upgrade a project, run the
  list "Upgrade to 0.15.0" at the end of this entry.
  - "Reviews due" (#109): a large release group says `Why:` and `Measure:` (`ticket.md` step 3) and, when released,
    becomes a row of the ROADMAP's new "Reviews due" table (group, why, measure or `none`,
    review date) instead of being deleted (`milestone-close.md` step 7). `ledger-lint.sh` warns,
    never fails, about a row past its date, with a missing field or with an unreadable date. The
    coordinator reviews such rows itself (`audit.md` step 3, `status.md`) and asks the owner only to
    drop or redirect something. **Upgrade (each ledger):** re-run `install-guards.sh <ledger-dir>`
    (the pre-commit hook runs a copy of the lint). Optional: add the table from the ROADMAP template
    now; the next release of a large group adds it. A ROADMAP without it stays valid.
  - A plan without objections is refused (#111): `bootstrap.sh` and `init-ledger.sh` (new `--plan`)
    run the new `plan-check.sh` before they create anything and refuse a PLAN without a non-empty
    "Objections" and a non-empty "Rejected options" section, in one line. Only the presence of the
    sections is checked, not their quality.
    Without a plan: `bootstrap.sh` refuses to create a project (no repo yet, or `TEMPLATE.md` still
    in it). Re-runs, `--ledger-only` and `init-ledger.sh` (adoption, existing ledger) work as
    before, and so does a re-run with the plan the project already has.
    **Upgrade:** existing projects and ledgers: nothing to do. New project: give the PLAN both
    sections and pass it with `--plan` to `bootstrap.sh`, or to `init-ledger.sh` when you create
    the ledger directly.
  - A behaviour rule is tried before it is added (#108): `trials/README.md` (3 to 5 cases, each run
    with and without the rule, judged by patterns fixed before the run; no difference means the
    rule is not added), `trials/trial.py`, one worked example on an existing rule, and
    `tests/rule-trial-test.sh`. For work on the kit itself; nothing in the plugin changes.
    **Upgrade:** none.
  - A spec in the issue for a risk area (#113): an issue in a risk area of PROFILE section 6 (no
    second list) gets a Spec section when the coordinator creates it: invariants, how it splits
    into PRs, the way back, the tests (`task-issue.md`; `ticket.md`, "Spec for a risk area"). The
    Reviewer approves it before the agent starts (`milestone-start.md` step 2; `reviewer.md`, "Spec
    review": its input and verdict), the coordinator comments `Spec approved: <date>`, and the PR
    review checks the diff against it. PRs target 400 hand-written lines, or say why not
    (`review-checklist.md`; a risk area is split as before). Other issues are unchanged. The trial
    cases are in `trials/risk-spec`, not run, so its effect is `UNVERIFIED`. **Upgrade (each
    project with risk areas in section 6):** work already started needs nothing; give each open risk-area
    issue that was not handed out a Spec section and have it approved before its agent starts.
  - An idea is challenged before the plan, and the owner is asked with cards (#112). `kickoff.md`
    step 1 replaces the five-question interview: the owner tells the whole idea, a fresh subagent
    argues against it from five angles (it may conclude "do not build"; it writes "not searched"
    when it cannot search the web), then one round of cards (a second only when the direction
    changes). Stack and structure come from the owner's standard; budget and releaser are defaults
    in the plan. The plan records "Objections" and "Rejected options", and step 4 passes `--plan` to
    `init-ledger.sh`. `adopt.md` does the same for the work that comes next; `ticket.md` has a short
    form for a new large group. Their trials (`trials/challenge-*`) are written, not run:
    `UNVERIFIED` that the text changes behaviour. **Upgrade:** none; it applies to the next new
    project, adoption or large group. A coordinator's running session keeps the old text until it
    rereads the procedure.
  - Verification debt with unit, age and who it waits on (#116): the ROADMAP's table gains `Unit`,
    `Since` and `Waits on` (agent, owner, money, device, deploy). `ledger-lint.sh` warns, never
    fails, about an `agent` row older than 14 days or without a readable `Since`. The coordinator
    puts `agent` rows first in the unit's backlog (`audit.md` step 6; nothing blocks other work);
    rows that wait on the owner are one line in `status.md`. Also in the "Reviews due" check: `Review by`,
    `Review` and `Measured by` are found by name, a due or review column wins over another date,
    a bare `##` ends the section, an indented `<!--` hides nothing, a very long line of comments is
    read in linear time. **Upgrade (each ledger):** re-run `install-guards.sh <ledger-dir>`
    (the pre-commit hook runs a copy of the lint), then add the three columns to "Verification debt" and
    fill them (they are found by name). The old three-column table stays valid and is not checked.
  - Live proof for work on outside integrations (#114): an issue whose result depends on a vendor's
    API, a device or another program says `Live proof: <PR | waiting>` and, in two lines, what
    counts (`task-issue.md`; `ticket.md`, "Live proof"). `PR`: the evidence of a real run is in the
    PR, a mock does not count. `waiting`: the PR may merge and the run becomes a "Verification debt"
    row (`review-merge.md` step 5). A paid integration: one smallest run, with its price, only after
    the owner's yes (`Live proof approved` on the issue). The Reviewer checks the line. Other
    issues are unchanged. The trial cases are in `trials/live-proof`, not run, so its effect is
    `UNVERIFIED`. **Upgrade (each project with outside integrations):** give each open issue built
    on one that was not handed out the line; work already started counts as `waiting` (a debt row at
    its merge). Merged work needs nothing.
  - Agents check their packs before "PR ready" (#115): the unit brief has a `Packs:` line, and rule 4
    has the agent go through each pack's "Checklist" and write one `Pack check:` line per pack into
    the PR. `ui-product` gains a focus and keyboard list, `saas-multitenant` migrations, locks and data
    exposure; the shared list stays in `review-checklist.md`. The Reviewer also looks for errors
    swallowed silently and for tests that would not catch the bug. No new gate: a missing line is
    named under "Unverified". The trial cases are in `trials/pack-self-check` and
    `trials/silent-errors-weak-tests`, not run, so the effect is `UNVERIFIED`. **Upgrade (each
    project with packs):** new briefs get the Packs line; send it and rule 4's "Packs:" paragraph once to each
    running agent session, or leave it until the session's next brief. Open PRs need nothing.
  - **Upgrade to 0.15.0 (each project, from 0.14.1):** the ordered list of the Upgrade items above.
    From an older version, run the earlier Upgrade lists first.
    1. **Ledger guards (#109, #116), each ledger:** re-run `install-guards.sh <ledger-dir>` (the
       pre-commit hook runs a copy of the lint).
    2. **Verification debt (#116), each ledger:** add the three columns `Unit`, `Since`, `Waits on`
       to "Verification debt" and fill them. Optional (#109): add the "Reviews due" table.
    3. **Risk areas (#113), each project with risk areas in section 6:** give each open risk-area
       issue that was not handed out a Spec section and have it approved by the Reviewer before its
       agent starts; work already started needs nothing.
    4. **Live proof (#114), each project with outside integrations:** give each open issue built
       on one that was not handed out the `Live proof:` line; work already started counts as
       `waiting` (a debt row at its merge).
    5. **Packs (#115), each project with packs:** send the Packs line and rule 4's "Packs:"
       paragraph once to running agent sessions, or at the next brief.
    6. **Ledger:** set `Kit: 0.15.0 (...)` under `Updated:` in `COORDINATION.md`.
- **0.14.1** (2026-11-30): a patch release, the release group "Group Process phases 0 and 1": the
  process measured (`process-report.py`), cheaper and clearer model and effort choices, a CI watch
  that follows run ids, and fixes to merge-reminder, `merge-pr.sh`, `prune-worktrees.sh` and the
  lean-tools notes. To upgrade a project, run the list "Upgrade to 0.14.1" at the end of this entry.
  - Lean tools, where they apply (#91): a desktop worktree session reads project settings from the
    main checkout's root, a CLI session from its worktree, so on the desktop the set needs a main
    checkout that holds it. `disableClaudeAiConnectors` has no effect in desktop sessions and
    `skillOverrides` none on plugin skills; the catalog's `cloudflare:*` overrides are replaced by
    `enabledPlugins` `"cloudflare@synced": false` (documented, not run). Deny rules for the app's
    in-process servers are `UNVERIFIED` and no desktop saving is claimed (`profile.md`, "Tools";
    `audit.md` step 14). **Upgrade (each unit repo with a lock):** re-run `install-guards.sh --tools
    "<groups>" <worktree>`, commit both files through a PR, then fast-forward the main checkout.
  - Model and effort by tier (#94): the coordinator picks `Run: <tier>/<effort>, <reason>` per
    task (`light`, `standard`, `strong`; effort `medium` by default) and maps the tier to its
    runtime; the kit names no model and both agents' definitions dropped theirs. The PROFILE
    template has a "Run limits" line instead of the model column; `roles.md`, "Model and effort",
    says what each way of setting the effort really gives (a session start is capped at the
    starter's level, so a higher one is set right after). **Behaviour change:** the Reviewer and
    the one-off builder called without a model now run on the coordinator's. **Upgrade (each
    profile):** nothing is forced, an old model column stays valid as a limit; at its next edit
    move what is a real limit to "Run limits" and drop the rest. Standing briefs: "Run:" for
    "Model:".
  - Text clean-ups (#95): a session is detached only when it is nested (`get_session` with `self`
    shows `parentSessionId` and no `detached: true`); the rule lives in `sessions.md`, the other
    files link. Calls that reach outside the session go alone in their own message only where the
    app's hook rewrites them (`sessions.md`). The unit brief gets a short macOS shell note (zsh
    globs, BSD `sed`/`date`, bash 3.2). **Upgrade:** none; re-paste the unit brief to take the note.
  - `merge-pr.sh` closes the linked issues after a merge into a non-default base (#90):
    `closingIssuesReferences` is empty there, so it also reads the PR body for `close[sd]`,
    `fix(es|ed)` and `resolve[sd]` with `#N` or `owner/repo#N` (several per body; not in code
    blocks or inline code; `Refs #N` closes nothing), each issue once. **Upgrade:** none.
  - Who deploys (#93): the product's coordinator deploys, after the owner approved the release; a
    red smoke stops and reports, with no automatic rollback; a profile may name another deployer.
    `profile.md` section 9, the PROFILE template, `milestone-close.md` and `roles.md` agree.
    **Upgrade (each profile):** check section 9 "Deploy": a line "The coordinator never deploys"
    is out of date; name who deploys and who decides a rollback.
  - `process-report.py` measures the agent process per issue and per PR, for a baseline before a
    process change (#92): cost per issue, share above 250k context, model and real effort from the
    transcript, review rounds, PR size. It counts a forked session's copied messages once and skips
    the assistant copies in `api-request-blob` rows. `token-report.py` is unchanged. Test
    `process-report-test.sh`. Review findings (#97): linked-issue lists with the separators `/ + ;`
    and a space, PR-ready lines such as "PR ready (PR 198) head ..." give the right number (a report
    with no number is counted in `ready_without_pr`, not as a PR), `PR #N of owner/other` is taken as
    local, long words are read in linear time, and a whole-group run without `--prs` merges equal
    issue numbers across repos. **Upgrade:** none.
  - `prune-worktrees.sh`: fresh writes in `.venv` and `.next` no longer keep a finished worktree
    (#44), unless the folder holds a nested `.git`; a tree that cannot be read in full is kept, and a
    worktree named like a skipped folder still gets its age check. The unit brief, `oneoff-builder` and the UI pack say draft shots go outside the
    worktree. **Upgrade:** a running dev server no longer keeps its worktree: `git worktree lock` a
    preview that must stay.
  - `ci-watch.sh` watches run ids and reruns once on a proven infra failure (#13).
    `ci-watch.sh <owner/repo> --run <run-id>` watches one workflow run and exits with its
    conclusion (no stale-head, not-open or no-checks there). In PR mode a run whose job failed
    only outside its own steps (a real post step failed or was cancelled, or the job was cancelled
    after every step) is rerun once (`gh run rerun --failed`), only for a reported `<sha>`, a
    `pull_request` run of the first attempt on the PR's head; every other failure is red, labelled
    `[infra, not rerun: <why>]`, and `--run` never reruns. On red it prints the failed job and step
    and the last 30 log lines before the last line. What the API does not prove is red (the state
    rules are in the script header). **Behaviour change:** a PR whose checks are all skipped is now
    red (was green). Test `ci-watch-test.sh` (fake gh). **Upgrade:** none.
  - merge-reminder looks up and records only an allow-list of shapes (#20): `[GH_REPO=x/y] gh pr merge`
    with literal arguments, as a top-level command of a plain list. With `-R` or a github.com PR URL
    whatever stands beside it does not matter (except `GH_HOST`). Without, only harmless commands may:
    a `cd` before or after the merge (the hook sees the directory after the command), an exported
    `GH_REPO` or a missing `cwd` is enough for the generic reminder. Everything else that may run a
    merge (`bash -c`, `if`, `$(...)`, `sudo`, `env`, another host, an unknown flag) is reminded without
    a lookup; some of these were recorded before. Text in heredocs, quotes and comments stays silent.
    Also missing from the #11 entry: the CI watch reminder fails open (no python3, or its reader
    crashes: "PR ready" anywhere in the text reminds). Tests cover a reader crash in both hooks.
    **Upgrade:** none.
  - **Upgrade to 0.14.1 (each project, from 0.14.0):** the ordered list of the Upgrade items above.
    From an older version, run "Upgrade to 0.14.0" first.
    1. **Lean tools (#91), each unit repo with a lock:** re-run `install-guards.sh --tools "<groups>"
       <worktree>`, commit both files through a PR, then fast-forward the main checkout.
    2. **Model and effort (#94), each profile:** nothing is forced; at its next edit move what is a
       real limit to "Run limits" and drop the rest. Standing briefs: "Run:" for "Model:".
    3. **Who deploys (#93), each profile:** check section 9 "Deploy": a line "The coordinator never
       deploys" is out of date; name who deploys and who decides a rollback.
    4. **Worktree previews (#44):** a running dev server no longer keeps its worktree;
       `git worktree lock` a preview that must stay.
    5. **Ledger:** set `Kit: 0.14.1 (...)` under `Updated:` in `COORDINATION.md`.

- **0.14.0** (2026-11-29): coordinator cost, and upgrades and parity, in one release (the release
  groups "Coordinator cost" and "Upgrades and parity"; there is no 0.13.0). To upgrade a project,
  run the ordered list at the end of this entry.
  - The Stop guards no longer trap a turn (#84, v0.14.0). `next-guard.sh` and
    `rotation-guard.sh` deleted their own block count when they let a stop through at the cap; when
    the other guard blocked that same stop, the count began again, so out of phase (a merge after the
    first rotation block, or hard crossed after the first Next block) they alternated without end. The
    count now lasts the whole turn and only the first stop of a turn clears it (`stop_continues`
    and `turn_blocks` in `lib.sh`); an old count no longer carries over into a later turn either. Limits
    are unchanged: 3 blocks per guard and turn, a PR merged during the turn starting the Next count again.
    Antigravity: its hook docs say Stop input has `continuationActive` (true after a Stop hook kept
    the turn going); when the field is missing, `executionNum` above 0 counts as that. No live
    Antigravity run; both fields are `UNVERIFIED` there, and input with neither field is not capped.
    Consequence: Antigravity may omit `continuationActive` when it is false; if `executionNum` also
    does not reset per turn, the rotation guard (and the Next guard, until a merge or a cleared pending
    Next) stays off for the rest of the session after its first cap.
    `rotation-guard-test.sh` runs both guards out of phase, with and without a stale let-through
    file, directly and through `ag-chain.sh`.
    **Upgrade:** none beyond the kit install. A running Claude Code session keeps its loaded
    hooks: rotate the coordinator onto the new kit (step 1 of the list below).
  - `ag-install.sh` can be run again after a failed first run (#85, v0.14.0). It
    cloned with `--no-checkout` straight into `--dir`, so a run that died before the checkout
    (unknown `--tag`, manifest mismatch, interrupt) made every later run say "has local changes".
    It now clones and checks out in a temp folder next to `--dir`, moved into place last and removed
    on failure (a `kill -9` can leave `<dir>.new.*`, safe to delete); a clone the old script left
    without an index and without files is completed. A clone with local changes is still refused.
    Also: a relative `--dir` is made absolute and success is reported only when the link resolves;
    refused are a clone whose `origin` is not `--repo` and a `--dir` that is part of or inside
    another git repo. `ag-install-test.sh` covers it.
    **Upgrade:** none per project; on the Mac mini, run the new `ag-install.sh` at the release (also after
    a failed run; nothing to delete first).
  - Lean agent tools reach existing unit repos (#56, release group "Upgrades and
    parity", v0.14.0). No existing repo had `.claude/lean-tools.lock.json`, and agent first calls
    still cost 73-85k tokens (the saving first expected here, about 25k per call, did not appear
    in desktop worktree sessions: #91). `references/profile.md` and the
    PROFILE template name the owner-approved default groups per unit kind (`none` for API, docs and
    CLI; `browser semi-design` for web UI; `ios-simulator` for iOS; plus `cloudflare` for units that
    deploy there), and the unit table has a `Tools` column (the old `Tools:` line stays valid).
    `audit.md` step 14 checks that the lock is committed on the integration branch and the row names
    its groups, and flags the unit with #56 otherwise. The keys are Claude Code's; no effect
    is claimed on Antigravity (`UNVERIFIED`).
    `agent-tools-test.sh` runs every default; `structure-test.sh` covers the texts and that the list
    below keeps every step, in order.
    **Upgrade (each project):** the ordered list "Upgrade to 0.14.0" at the end of this release.
  - Worker stall check on both runtimes (#59, release group "Upgrades and parity",
    v0.14.0). An Antigravity worker stalled about 50 minutes with uncommitted work and no report
    before anyone noticed; #10's report guard covers Claude Code agents only. New
    `scripts/stall-check.sh` flags, from local git and the reports `report-sent.sh` records (it
    now also records the agent's worktree), a worktree of an "In progress" ledger issue with
    uncommitted or unpushed work and neither work nor a report for 30 minutes: `ASK` (one message
    to the worker), then `OWNER` (one Owner queue line) when the ask goes unanswered for 30
    minutes. New hook `hooks/stall-notice.sh` (UserPromptSubmit; Antigravity PreInvocation via
    `ag-chain.sh`) runs it in a registered coordinator at most every 15 minutes, no network, and
    passes on only those lines. `audit.md` step 15 runs it too. `stall-check-test.sh` and
    `parity-test.sh` cover it.
    Reports sent before the upgrade (no recorded worktree) count for the worktree whose HEAD or
    pushed head they name; state is written only after the output, so a run the hook's deadline
    kills asks nobody and records nothing.
    **Upgrade (each project):** none beyond the kit install; a coordinator registered without
    unit dirs (`register.sh <session> <ledger>` only) gets no stall notice: register again with
    the unit dirs, or run `audit.md` step 15.
  - Kit upgrade path (#54, release group "Upgrades and parity", v0.14.0). 13 of
    17 coordinators ran 0.10.0 in the week 0.11.0 and 0.12.0 shipped, and no upgrade step reached
    an existing project (lean tools reached none). The SessionStart hook now ends each of its
    messages with one kit line: `Coordinator kit <v>.`, or, when a newer one is installed for
    this runtime (Claude Code: `installed_plugins.json`; Antigravity: the plugin link's
    manifest), `Coordinator kit <v> runs here; <new> is installed: rotate this session at the
    next safe point (...)`. The running version is recorded per session: Claude Code takes it
    from `CLAUDE_PLUGIN_ROOT` at every start (a fresh session on the new cache is never told to
    rotate); Antigravity keeps the one of the conversation's first start, since `ag-install.sh`
    rewrites the manifest in place. New hook `hooks/kit-notice.sh` (UserPromptSubmit;
    Antigravity PreInvocation via `ag-chain.sh`) gives the same line once per newer version on
    a later owner turn, only in sessions SessionStart recorded. So a session learns it is
    behind at its next start, resume, compaction or owner turn. No network call, silent folders
    stay silent, fails open (`kit_line`, `kit_notice` and helpers in `hooks/lib.sh`). New `audit.md` step 14 checks per project the running kit, the
    ledger pre-commit hook, `.claude/lean-tools.lock.json` and the report-guard config per unit
    repo, and lists the Upgrade items not yet done since the ledger's new `Kit:` line
    (`init-ledger.sh` fills it). `milestone-close.md` step 8 and README "Releasing the kit" step
    4: the kit release installs it on both runtimes and sends every project coordinator one
    message with the Upgrade list. Every entry since 0.11.0 now ends with an **Upgrade** list.
    Ride-along: `parity-test.sh` gets the cases for `report-guard.sh` and `report-sent.sh` (#79
    and #80 merged apart, so `main` was red). `hooks-test.sh`, `parity-test.sh` and
    `ledger-lint-test.sh` cover it.
    **Upgrade (each project):** run `audit.md` step 14 once, then add
    `Kit: 0.14.0 (...)` under `Updated:` in `COORDINATION.md`; rotate every session whose kit line
    says a newer kit is installed.
  - Lean-tools lock safety (#38, prerequisite of #56, v0.14.0). `lean-tools.py`
    writes `.claude/lean-tools.lock.json` before `settings.json` and puts the old lock back when
    `settings.json` cannot be written, so kit-added entries never look like the user's; a failed
    write exits 1 with `lean-tools: cannot write ...` and both files as they were. A missing lock
    while `settings.json` already holds exact catalog entries prints one warning naming them (first
    six) and the fix: new `--adopt-existing` (`install-guards.sh --tools "<groups>"
    --adopt-existing`) records every exact catalog match as the kit's. Output contract unchanged
    (stdout `written` / `unchanged`). `adopt.md` step 4 says to commit the lock with the settings.
    `agent-tools-test.sh` covers the warning, adoption, an unwritable lock and unwritable settings.
    **Upgrade (each unit repo with a lean tool set):** `install-guards.sh --tools "<the unit's
    Tools groups>" --adopt-existing <unit>` when `.claude/settings.json` holds catalog entries
    but no `.claude/lean-tools.lock.json` (the warning names them), then commit both files
    through a PR; a unit without a lean tool set runs step 6 of "Upgrade to 0.14.0".
  - Ledger lint budgets (#57, release group "Upgrades and parity", v0.14.0).
    `ledger-lint.sh` warns when a `coordination/handover/*.md` note is over 150 lines or 10k
    characters ("knowledge goes to the unit's docs"; `HANDOVER_MAX_LINES`,
    `HANDOVER_MAX_CHARS`). The finished-work warning now lists the lines oldest first with each
    one's age in days (the line's last commit by `git blame`, an uncommitted line is new; outside
    git the `Updated:` date). Making old finished work an error is opt-in: `FINISHED_DAYS=<n>` in
    `<ledger>/.ledger-lint` (default 0, off) fails a list item older than n days, dated by its
    newest line, and the error names the `FINISHED_DAYS=0` escape. Prose, table rows, the Owner
    queue and items still live ("not done", or waits / open / needs / until / check /
    `UNVERIFIED` / a `#ref` after the finished word) never error. Upgrading changes no ledger's
    exit code. `state-files.md` documents the rule; `ledger-lint-test.sh` covers both rules.
    **Upgrade (each ledger):** `install-guards.sh <ledger-dir>` (the pre-commit hook runs a copy of the lint; the copy is refreshed only by a re-run).
  - Agent-side report guard (#10, prerequisite of #59, v0.14.0 "Upgrades and
    parity"). Agents ended turns with a PR pushed and no report, so the coordinator never learned
    it was ready and both sides idled. New Stop hook `hooks/report-guard.sh` (Claude Code Stop;
    Antigravity Stop through `ag-chain.sh`): in an agent session of a unit turned on with
    `install-guards.sh --agent <project>`, when the branch has an open PR whose head no report
    of this session covers, the stop is blocked with "send PR ready (head, CI state) to
    Coordinator: <project>, and post it as a PR comment". New PostToolUse hook
    `hooks/report-sent.sh` records `PR ready:` / `blocked:` / `Draft ready:` / handover reports;
    `ag-chain.sh` gains a `post` mode so Antigravity's `send_message` runs it next to the
    Next-sent hook. An agent is known by the brief's line "Your coordinator is the session
    **Coordinator: <project>**" in a user message (attachments such as AGENTS.md and tool results
    do not count) or a sent report; `blocked:` / `Draft ready:` / `handover` reports cover the
    head that was pushed when they were sent; no gh call once the pushed HEAD was reported.
    Silent in coordinator and non-agent sessions, on integration and release branches, without
    a PR, and on any error; at most 3 blocks per turn. The unit brief asks for the PR comment; `adopt.md` step 4
    passes `--agent`. `report-guard-test.sh` covers it.
    **Upgrade (each unit clone, on every machine):** `install-guards.sh --agent <project> <unit>`; briefs keep the line "Your coordinator is the session **Coordinator: <project>**".
  - Profile names the model per runtime and who approves merges (#58, release
    group "Upgrades and parity", v0.14.0). One coordinator asked the owner 54 times in a week
    for leave to merge, though no profile said so; a unit table with one model column could not
    hold both runtimes' models. The PROFILE template's unit table has `Model per runtime`
    (`Claude: <model>, <effort>; Antigravity: <model>`, also for the coordinator role), and Flow
    has `Owner approves merges into: none` (kit default: the coordinator merges on green CI and
    a passed review; the owner approves releases only). `references/profile.md` explains both;
    SKILL "Where the human is needed" item 6 and `review-merge.md` step 6 ask the owner only
    about the branches that line names; `merge-pr.sh` reads the line like `Merge method:` and
    refuses a named base without `--owner-approved`; `audit.md` step 10 flags owner merge asks
    the profile does not back and profiles missing either line. `merge-pr-test.sh` and
    `structure-test.sh` cover it. Same on Claude Code and Antigravity (text and a bash script).
    **Upgrade (each project):** add `- Owner approves merges into: none.` under `PROFILE.md`
    "Flow" (or the branches the owner names, with a `DECISIONS.md` row), and write every unit's
    and the coordinator's model as `Claude: <model>, <effort>; Antigravity: <model>`.
  - Antigravity runs the released kit (#55, release group "Upgrades and parity",
    v0.14.0). The Mac mini's Antigravity plugin was a link to a working copy on
    `feat/antigravity-dual-runtime` (equal to an old `main`, eight commits behind, manifests
    0.10.0 and 0.11.1), and SKILL claimed identical hook guards on both runtimes. New
    `scripts/ag-install.sh`: a clone checked out at the newest release tag, the plugin link
    repointed; `--check` reports `ok` / `STALE`. README "Antigravity" and "Releasing the kit"
    (the release runs it on the Mac mini). SKILL "Two runtimes" lists what Antigravity does not
    enforce: the merge reminder and the Next-sent note are silent (the merge is still recorded and
    the Stop guard still blocks), no builder exemption in the edit guard, no merge let-through in
    the rotation guard, and whether PreInvocation hooks run there is `UNVERIFIED` (none of 227
    local Antigravity transcripts, 8 of them registered coordinators, shows any hook output), so
    the coordinator starts the CI watch and measures its context unprompted. New
    `tests/parity-test.sh` (every hook with an Antigravity payload; a hook without a case fails)
    and `tests/ag-install-test.sh`; `structure-test.sh` checks the SKILL and README text (it
    already fails when the two manifest versions differ, since 0.12.0).
    **Upgrade:** none per project; the Mac mini runs `ag-install.sh` at each release (README "Releasing the kit").
  - Staffing caps (#53, release group "Coordinator cost", patch, v0.14.0). In a
    week the app refused 21 starts over its caps and 16 cards for another repo's agent. New
    `references/sessions.md` "Staffing caps" (one home): on Claude Code at most 5 agents working
    at once and 10 starts per owner message; the rest go to the ledger's "Pending starts" and
    start first on the next owner turn; an agent for another repo starts only in an
    owner-started turn (`user_asked` with its folder), never as a card; Antigravity has no cap.
    SKILL "Where the human is needed" item 5 and `milestone-start.md` step 4 link to it; the
    COORDINATION template dates each pending start; `audit.md` reports pending starts older than
    one owner turn. `structure-test.sh` checks the home, the links and the one-home phrases.
    **Upgrade (each ledger):** add the "Pending starts" section of the `COORDINATION.md` template if it is missing.
  - Builder lockout fix (#69, release group "Coordinator cost", patch batch).
    `coordinator-guard.sh`: when a `coordinator:oneoff-builder` is refused in a worktree another
    builder claimed, the agent claim that call created is removed, so the builder can still write
    in its own new `builder-<name>` worktree (before, it was locked out for the session). The
    coordinator itself and Antigravity stay guarded as before. Ride-alongs from the #60 Reviewer:
    `merge-pr.sh` reads a bold `**Merge method:** squash` label (the strip now skips whitespace);
    `structure-test.sh`'s 50%-of-soft check fails on a missing file; `procedures/handover.md`
    links the archive procedure in `references/sessions.md` instead of restating it.
    **Upgrade:** none.
  - `archive_session` goes alone in its own message (#52, patch, rides with
    v0.14.0). 108 of 248 archive calls were refused in a week, 67 because the app's hook rewrites
    the archive input, which voids auto mode's verdict on every call sent in the same response.
    The archive procedure (`references/sessions.md`) now says: call it alone, never in parallel
    with other calls, then the existing fallback; SKILL's sessions summary, `review-merge.md`
    step 6 and pitfall 38 say it once, and both merge reminders of `merge-reminder.sh` name it.
    Antigravity (`swarm kill`) is unchanged. `structure-test.sh` (one home, the four files) and
    `hooks-test.sh` cover it.
    **Upgrade:** none.
  - Kit text cites no project decision ids (#51, release group "Coordinator
    cost", v0.14.0). Ids such as C-015 named Semi Group decisions but mean other rules in other
    ledgers. SKILL references (`sessions.md`, `profile.md`, `state-files.md`, `pitfalls.md`,
    `review-merge.md`, `packs/ui-product.md`) and `check-context.sh` now give the rule's reason
    in a few words instead; `state-files.md` no longer cites a wrong id for one ledger commit per
    turn. `structure-test.sh` fails on `C-[0-9]{3}` in skills (outside `templates/`), agents,
    commands, hooks and `check-context.sh`. Changelog entries below keep their history.
    **Upgrade:** none.
  - Delegation split (#63, release group "Coordinator cost", v0.14.0). The kit
    now says when the coordinator gives a task to a background `oneoff-builder` subagent and when
    to an agent session, instead of using the subagent only as the no-sessions fallback. Home:
    `references/sessions.md` "Subagent or session (delegation split)". Subagent: self-contained
    one-round work (docs, fixtures, investigations, audits, version bumps, codemods, small fixes)
    outside every Reviewer-mandatory risk area, expected under about 150k context, and every
    brief while sessions cannot be started. Session: product feature issues, risk areas,
    `Draft: required` UI, work likely to need review rounds, work longer than the coordinator's
    session. The profile may override it per unit (`Delegation:` line in Budgets or the unit
    table). A builder that finds the work too large stops, pushes and reports
    `blocked: needs a session`; the coordinator starts a session on that PR. Fix rounds on a
    subagent PR resume the same subagent by its agent id, else a fresh builder gets the PR and
    the findings only. Both runtimes are mapped (Agent tool / `invoke_subagent`; start session /
    `swarm`). `profile.md`, the PROFILE template, `milestone-start.md`, `review-merge.md`,
    `oneoff-builder` and the SKILL runtime map link to it (SKILL.md 11,953 characters).
    `structure-test.sh` checks the home, the links, the override and the one-home phrases.
    **Upgrade:** none (a `Delegation:` line in the profile is optional).
  - One home per rule (#60, release group "Coordinator cost"). SKILL.md, loaded on
    every coordinator call, goes from 21.6k to 11.8k characters (budget 12,000); no rule's meaning
    changes. New `references/sessions.md` is the one home for placing, naming, messaging,
    archiving (the archive procedure) and rotating sessions; SKILL keeps the runtime map, the
    routing table, "Where the human is needed", the loop and one summary line per moved rule. The
    same-session rule and the merge notice live in `review-merge.md` step 9 (coordinator) and
    `unit-brief.md` rule 11 (agent); "PR ready on push" in `unit-brief.md` rule 4 and
    `review-merge.md` step 2. `workflow.md`, `profile.md`, `roles.md`, `pitfalls.md` and the
    PROFILE template link to those homes. `structure-test.sh` fails when a rule's key phrase
    appears more than once outside its homes, and when SKILL.md is over budget. Ride-along (#49):
    `merge-pr.sh` reads a backticked, quoted or bold `Merge method:` value (`` `squash` ``) as
    that method, no longer as merge; `merge-pr-test.sh` covers it.
    **Upgrade:** none.
  - Builder subagents write without `--no-guard` on Claude Code (#64, release
    group "Coordinator cost", v0.14.0). The edit guard lets a call through when its PreToolUse
    input carries `agent_id` (Claude Code sets it only inside a subagent) with `agent_type`
    `coordinator:oneoff-builder` (or `oneoff-builder`), and the path lies inside a linked git
    worktree `<unit>/.claude/worktrees/builder-<name>/` of a registered unit: the name must match
    the entry on disk (case included), and the real paths of the worktree and the file must stay
    inside the real unit (no symlinked `.claude`, `worktrees`, worktree or file). The first builder
    that writes there claims it, keyed on the worktree's device and inode: one worktree per
    builder, one builder per worktree. The claims live under `$COORDINATOR_HOME/state/*/builders/`,
    which edit tools may not write. Everything else is judged as before, so the coordinator's own
    edits stay refused, also inside a builder worktree, and a builder writing elsewhere in the
    unit is refused. Antigravity's hook input names no subagent (checked against the hook contract
    shipped in its language server), so there builders keep the `--no-guard` fallback. Known
    limits: Bash redirections and `tee` stay unguarded (the hook matches edit tools only); the
    `agent_type` value of the plugin agent is assumed from the Agent tool's listing, and a wrong
    guess refuses the builder (fail-safe, then `--no-guard`). `oneoff-builder` creates its
    worktree at that path; SKILL, `coordinator-register.md`, `milestone-start.md`, the profile
    reference and pitfall 28 drop the `--no-guard` step for Claude Code. `hooks-test.sh` covers
    both runtimes' payloads.
    **Upgrade (Claude Code coordinators):** a coordinator registered with `--no-guard` only so that builders could write: register again without `--no-guard`.
  - The manual "measure every context on every owner message" rule is gone (#48,
    release group "Coordinator cost"); it was followed in about 60 of 650 owner turns. The rule
    moved to a machine check: the rotation guard (#47) measures the coordinator's own context on
    every owner turn, and `review-merge.md` step 9 measures an agent's context before its Next.
    SKILL "First thing" step 3 is now one line pointing to both; `workflow.md` section 7 says the
    same, and the SessionStart hook no longer prints "Measure contexts on each owner message."
    `structure-test.sh` fails if any procedure, hook or script asks for a measurement on every
    owner message.
    **Upgrade:** none.
  - Rotation guard (#47, release group "Coordinator cost"). Coordinators spent 72%
    of their tokens after passing soft because rotation was only a sentence. New
    `hooks/rotation-guard.sh` (UserPromptSubmit and Stop; Antigravity PreInvocation and Stop
    through the new `hooks/ag-chain.sh`) measures the registered coordinator's context from its
    transcript, with the thresholds of `check-context.sh --role coordinator --profile <ledger>`
    (new `--porcelain` output). Past soft: one line per owner turn, `Coordinator at <k>k / soft
    <s>k: rotate now (procedure handover.md, then a replacement)`. Past hard: the end of an
    owner-started turn is blocked until `coordination/handover/coordinator.md` is committed in this
    session; a merge in flight is let through once; on Remote Control the coordinator also puts the
    rotation first in the Owner queue (the handover still lifts the block). No rotation while a background subagent runs: the
    soft line says to wait, the hard block names it once and then lets the turn end to wait (or it
    goes into the handover as "running: <agent>, <task>"). Fails open on any error. SKILL
    "Sessions", `token-economy.md` rule 10 and `handover.md` define a coordinator's soft (rotate at
    the next owner desktop turn) and hard (rotate in this turn). `rotation-guard-test.sh` covers it.
    **Upgrade:** none (thresholds come from PROFILE Budgets when it has them).
  - `check-context.sh` is role- and profile-aware (#25, release group "Coordinator
    cost"). A session titled `Coordinator: …` gets the coordinator thresholds (300k / 450k) without
    `--coordinator`; `--role coordinator|agent` sets the role for every session listed
    (`--coordinator` stays as its short form). `--profile <PROFILE.md | ledger>` reads soft and hard
    per role from the profile's Budgets section, in the wordings the Semi Group ledgers use; a value
    it does not give keeps the kit default. Each line now names the threshold it used:
    `<session>  334k / soft 300k: SOFT  <title>` (was `334k  SOFT`); HARD lines name the hard
    threshold. `SOFT_AT` / `HARD_AT` apply to agents only, as before. Same output on Claude Code and
    Antigravity transcripts. `check-context-test.sh` covers both roles, the title rule and PROFILE
    overrides.
    **Upgrade:** none.
  - `scripts/merge-pr.sh <owner/repo> <N> <head sha>` (#49, group "Coordinator cost"): the
    mechanical part of review-merge steps 1, 6 and 7 in one call with at most 6 lines of output.
    Refuses on a closed PR, a moved head, red, pending or missing CI; merges with the profile method,
    `--delete-branch` and `--match-head-commit`; closes linked issues off the default branch; records
    the pending Next itself (the merge-reminder hook does not see a `gh pr merge` inside a script), so
    the Stop guard still holds on Claude Code and Antigravity; `release/*`, `backmerge/*` and
    `coordinator/*` heads stay exempt (`next_exempt` in `hooks/lib.sh`). For a per-issue author it
    prints the session to archive and removes its worktree. `review-merge.md` uses it; the manual
    commands stay as the fallback. New `tests/merge-pr-test.sh`.
    **Upgrade:** none.
  - `scripts/ledger-commit.sh <ledger> "<message>"` (#50, group "Coordinator cost"):
    lint, commit (ledger paths only, plus optional extra paths), rebase and push the ledger in one
    call with one line of output, replacing the
    separate lint / add / commit / pull / push calls. SKILL.md, `state-files.md`, `workflow.md`,
    `pitfalls.md` and every procedure that commits the ledger call it; `audit.md` installs the
    ledger-lint pre-commit hook where it is missing. New `tests/ledger-commit-test.sh`; the structure
    test checks the docs name it.
    **Upgrade (each ledger):** `install-guards.sh <ledger-dir>` where the pre-commit hook is missing.
  - `bootstrap.sh` no longer requires a `changes` check (#45). The template's fast CI
    (agent-project-template#4, C-045) has no `changes` job; each lane job decides in its first step
    and always reports. Branch protection now requires the jobs of the new repo's
    `.github/workflows/ci.yml` (so a removed lane is never required; rerun after removing one) plus any
    `--check` names; matrix jobs or jobs with an expression name are skipped with a warning (add them
    with `--check`). A private repo on GitHub Free still gets the 403 warning and continues.
    `bootstrap-test.sh` checks the default list, a protected rerun after removing a lane, and runs in
    CI against a minimal template when the private template is not checked out.
    **Upgrade:** none (rerun `bootstrap.sh` on a repo after removing a lane, to refresh its required checks).
  - **Upgrade to 0.14.0 (each project, from 0.10.0 or later):** the ordered list of every Upgrade
    item from 0.11.0 to 0.14.0; run it instead of collecting them. A step marked 0.11.0 applies
    also to a project on 0.11.0 or 0.12.0 that never did it; skip what is already true. `<scripts>`
    is the new kit's `plugins/coordinator/scripts`.
  1. **Kit and coordinator.** The machine runs the new kit (Claude Code: plugin update;
     Antigravity, on the Mac mini: run the new `ag-install.sh`, also after a failed run, nothing
     to delete first (#85); `ag-install.sh --check` says `ok`). Rotate the coordinator onto it (an
     old session runs the old scripts and keeps its loaded Stop guards, #84) and register the new
     one with its ledger and all unit dirs (#59), without `--no-guard` if that was only for Claude Code builders (#64).
  2. **`PROFILE.md`.** Unit table: rename "Integration limit" to "Release", `by feature group;
     ceiling <N weeks or M PRs>` (0.11.0); models as `Claude: <model>, <effort>; Antigravity:
     <model>`, the coordinator's too (#58); a `Tools` column with each unit's groups (#56, defaults
     above; no owner question unless a unit needs others). Flow: `- Owner approves merges into:
     none.` or the branches the owner names (#58). Log it in `DECISIONS.md`.
  3. **`ROADMAP.md`, `COORDINATION.md`.** Regroup the roadmap under `#### Group <name> → vX.Y.Z
     (large|small)`, each group's blocking debt under it, and write the open group in "Integration
     ahead by" (both 0.11.0, entry "Migration" below); add "Pending starts" if missing (#53).
  4. **Ledger hook, on every machine.** `<scripts>/install-guards.sh <ledger-dir>` once, for
     0.10.0 to 0.14.0 together (#50, #57); then commit steps 2 and 3 with `ledger-commit.sh`.
  5. **Each unit clone, on every machine.** `<scripts>/install-guards.sh --agent "<project>"
     <unit>` (#10); every brief keeps the line "Your coordinator is the session
     **Coordinator: <project>**".
  6. **Each unit repo: one lean-tools PR** (0.11.0, #38, #56; needs python3; lanes of one repo
     share one PR with the union of their groups). In a fresh worktree on a
     `coordinator/lean-tools` branch from the integration branch:
     `<scripts>/install-guards.sh --tools "<groups>" <worktree>`; when it warns that the lock is
     missing (catalog entries are already there), run it again with `--adopt-existing`. Commit
     `.claude/settings.json` and `.claude/lean-tools.lock.json` (`git add -f` when the repo
     ignores `.claude/`), open the PR into the integration branch, review and merge it per `review-merge.md`. If a
     project rule leaves these files to the unit, make it an issue for that unit instead. Then
     fast-forward the unit's main checkout: desktop worktree sessions read their settings there,
     CLI sessions in their own worktree. No saving is claimed on the desktop (#91; `profile.md`,
     "Tools").
  7. **Agents.** Rotate each running agent once its current PR is merged: only a new
     session gets the lean set, on the desktop from the main checkout (step 6), in the CLI from its
     worktree; its brief's "Tools:" line names the groups. `blocked: need tool <group>` → add the group to the row, re-run step 6.
  8. **Audit.** Run `audit.md` (step 13 prunes finished worktrees daily, 0.11.0; step 14 the kit
     check, #54; step 15 stalled workers, #59), then set `Kit: 0.14.0 (...)` under `Updated:` in
     `COORDINATION.md`. A step still open keeps the old `Kit:` value; name it in the report.
- **0.12.0** (2026-11-26): Antigravity alongside Claude Code (#40). Every hook reads both
  payloads (`session_id` or `conversationId`, `tool_input` or `toolCall.args`) and answers in
  the runtime's own format; Claude Code output is unchanged. New `plugins/coordinator/plugin.json`
  and `hooks.json` for Antigravity's plugin discovery (same version as the Claude manifest),
  a runtime mapping table in SKILL.md, `check-context.sh` also reads Antigravity transcripts
  (`ANTIGRAVITY_BRAIN_DIR`, default `~/.gemini/antigravity/brain`), and the coordinator guard
  allows `~/.gemini/**`. The agents keep their Claude Code frontmatter (tools, read-only
  Reviewer, model); on Antigravity they are marked `subagent: true` and run with its default
  tool set. On Antigravity the merge and Next-sent reminders are silent; the Stop guard still
  holds an unsent Next.
  **Upgrade (each project):** on Antigravity, `ag-install.sh` on the machine that runs it
  (README "Antigravity"); nothing else per project.
- **0.11.1** (2026-11-26): builder subagents may write when sessions cannot be started. When
  the owner is on Remote Control or the coordinator runs as a terminal CLI session, the
  coordinator re-registers with `--no-guard` before it starts `oneoff-builder` subagents (they
  inherit its edit guard), for that case only; it still writes no unit code, and re-registers
  with the guard on when sessions can be started again. SKILL, milestone-start,
  coordinator-register, profile reference and pitfall 28 updated.
  **Upgrade:** none (a coordinator re-registers with `--no-guard` only while sessions cannot
  be started, and with the guard on again afterwards).
- **0.11.0** (2026-11-26): token economy and token audit, lean agent tool set, finished
  worktrees pruned, and the other entries below.
  - Token economy and token audit. New `references/token-economy.md` (11 rules measured on a
    real release: fewer, bigger calls; summaries instead of logs and screenshots; local gate =
    affected tests; never idle past the prompt cache; a "Known" section in every brief;
    pre-flight before fan-out; codemods for mechanical work; model per task type; review where
    it pays; rotate the coordinator early; measure and improve). New procedure and command
    `token-audit` and a `token-audit` skill: measure → find the causes → general rule into this
    plugin → project rule into the profile → report. New `scripts/token-report.py` (read-only,
    python3 standard library): tokens, calls, cache reads and rewrites, tool calls and largest
    tool results per session and subagent from Claude Code transcripts. PROFILE template
    section 8 gets a "Token economy" block, the unit brief a rule 13 and a "Known" section,
    `review-merge.md` lets the coordinator check small fix commits outside risk areas from the
    diff. Test `tests/token-report-test.sh`.
  - Lean agent tool set (#27, owner decision C-018). `install-guards.sh --tools "<groups>"`
    merges into the unit repo's `.claude/settings.json` the rules that turn off every optional
    tool group of the new `scripts/agent-tools.json` not kept: `permissions.deny` for whole MCP
    servers and tools (a whole-tool deny drops them from the agent's context), `skillOverrides`
    `off` for skills, `enabledPlugins` false for plugins, `disableClaudeAiConnectors`. What it
    adds is recorded in `.claude/lean-tools.lock.json` and only that is ever removed: an entry
    the file already had is never removed, a different value (a skill at `name-only`) is kept
    with a warning. Other keys stay, a re-run is idempotent, a kept group is switched back on,
    broken JSON or an unknown group writes nothing; UTF-8 kept, atomic write, a symlinked
    settings file writes its target (`lean-tools.py`, needs python3). New "Tools" line in the PROFILE template (section 2) and the unit brief; profile
    reference, kickoff and adopt pass `--tools`. Existing units: run it once per unit repo and
    commit both files through a PR. Test `tests/agent-tools-test.sh`.
  - Finished worktrees are removed (#28, owner decision C-019: 25 GB of finished agent worktrees
    filled the disk). New `scripts/prune-worktrees.sh` (dry run by default, `--apply` removes)
    removes a `.claude/worktrees/*` worktree only when it is unlocked, unchanged for 6 hours,
    clean (or only `--discard` matches), pushed, and with no live session in it or on its branch
    and no open PR for its branch (a failed lookup keeps it); never a
    branch, never a stray folder. review-merge step 6: after archiving a `per-issue` session,
    check its worktree is gone, else prune it. Audit step 12: prune once per working day over
    the units (a group coordinator over the group's root folder).
  - UI draft gate (#29, owner decisions C-022 and C-023). Task issues of `ui-product` units carry
    `Draft: required | not needed` (new screen, layout change or multi-step flow → required).
    The agent first builds a mock-data draft, sends the owner three screenshots per screen
    (desktop, iPad, iPhone) and reports `Draft ready:` (draft URL, files), then waits; on the
    owner's approval the coordinator comments `Draft approved: <date>` on the issue and sends
    `Next: build #<n> (same session)`, the same issue's build phase and so exempt from the
    same-session conditions. Review: a `Draft: required` PR links the approval and keeps no
    `_draft` route. Changed: ui-product pack, task-issue template, ticket step 2, workflow
    sections 4 and 5, review-merge step 5, unit-brief rule 10, profile reference, SKILL.md.
    The agent-side Stop hook (#10, not shipped yet) must accept `Draft ready` as a report.
  - Defaults from owner decisions C-015 and C-017 (#24). Coordinator thresholds soft 300k,
    hard 450k on any model and window (agents stay 250k / 400k; `check-context.sh
    --coordinator`). Reviewer size trigger: over 400 changed lines or 25 hand-written files,
    not counting `CHANGELOG.md`, `VERSION`, `package*.json`, lockfiles, `public/**` mirrors,
    `**/vendor/**` (the profile may add more); a release PR is exempt when every feature PR in
    it passed review. Ledger: at most one commit per coordinator turn. Changed: SKILL.md,
    profile reference and template, workflow, handover, review-merge steps 4 and 7, state-files.
  - Same-session next issue only under 175k AND only when no session can start (#23, owner
    decision C-016). `Next: #m (same session)` now also needs that the coordinator cannot start
    a session this turn (Remote Control, an automated turn, a refused start); the context limit
    is a cap (default 175k, a profile Budgets line), not 50% of soft. Changed: SKILL.md Sessions,
    workflow, profile reference and template, review-merge step 9, pitfalls 37.
  - CI for the kit (#26): workflow `tests` runs every `tests/*-test.sh` on each PR and push to
    `main`; the kit's gate is now "CI `tests` green", not pasted output. Fixed on the way:
    `merge-reminder.sh` failed to parse under macOS `/bin/bash` 3.2 (heredoc inside `$(...)`).
  - Release groups (#30, owner decision C-039). Releases go by feature group, not by a PR count:
    the backlog in `ROADMAP.md` is ordered groups `Group <name> → vX.Y.Z (large|small)`; large
    (UI/API/visible/breaking or apps must act) is its own group released whole with migration
    notes, small rides with the open group or a patch batch, an urgent fix is a patch at once.
    The "Integration limit" becomes a safety ceiling (default 2 weeks or 15 PRs) that only stops
    new feature work. Changed: principle 6, profile reference and template ("Release" column),
    ROADMAP and COORDINATION templates, state-files, ticket (group and size every issue),
    review-merge step 8, workflow "Bound", milestone-close (notes per group), audit, status.
    ledger-lint accepts old and new profiles and warns when a unit row dated "since YYYY-MM-DD"
    is past the ceiling days (`CEILING_DAYS`, default 14) or a `Group` heading lacks
    `(large|small)`.
  - Migration (existing projects keep working until they migrate): in `PROFILE.md` rename the
    "Integration limit" column to "Release" and write `by feature group; ceiling <N weeks or M
    PRs>` (keep your old number as the ceiling); in `ROADMAP.md` regroup each unit's ordered
    list under `#### Group <name> → vX.Y.Z (large|small)` headings (one theme each, large items
    alone, small ones with an open group or a patch group) and put the debt that blocks a group
    under it; in `COORDINATION.md` write the open group in "Integration ahead by" (`n PRs,
    since YYYY-MM-DD; group <name>`). Log it in `DECISIONS.md` (C-039) and tell the agents.
  - **Upgrade (each project):** each unit repo: `install-guards.sh --tools "<the unit's Tools
    groups>" <unit>`, then commit `.claude/settings.json` and `.claude/lean-tools.lock.json`
    through a PR, and add the unit's "Tools" line to `PROFILE.md`; each ledger:
    `install-guards.sh <ledger-dir>` (refreshes the lint copy of the pre-commit hook) and the
    release-group migration above; `prune-worktrees.sh` joins the daily audit.
- **0.10.0** (2026-11-18): one release standard, event-driven hooks, ledger-lint pre-commit,
  template gaps and an archive fallback.
  - Existing ledgers: re-run `install-guards.sh` (new pre-commit lint hook).
  - One release standard (#12). With a `develop`, a release is branch `release/vX.Y.Z` from
    `develop` → PR into `main` (a merge commit, never a squash) → tag → back-merge `main` into
    `develop` from `backmerge/vX.Y.Z` (conflicts resolved on that branch, no force-push);
    `develop` is never a PR head, so delete-branch-on-merge cannot delete it (milestone-close,
    workflow, PROFILE template, profile guide, kickoff, pitfall 10). The coordinator names its own
    branches `release/vX.Y.Z`, `backmerge/vX.Y.Z` or `coordinator/<topic>`. The Next-guard
    exemption is decided in `merge-reminder.sh` (the `gh pr view` that confirms the merge): a PR
    with a `release/*`, `backmerge/*` or `coordinator/*` head, or whose author is
    `$COORDINATOR_GH_LOGIN`, is never recorded as pending, so `next-guard.sh` makes no gh call (an
    agent naming its branch `coordinator/*` is exempt too; fail open when `gh` cannot answer).
    `COORDINATOR_GH_LOGIN` is optional and set in the hook environment (settings `env`); never set
    it to an account the agents share, it would exempt every agent PR. review-merge: the
    coordinator closes the linked issue after merging into `develop` ("Closes #N" fires only on the
    default branch). PROFILE template: a one-line note for tag-only repos.
  - hooks fire on events, not text (#11). merge-reminder reads the command as the
    shell would (heredoc bodies, comments and quoted text are ignored; `bash -c` and `eval` are
    read; the exit code is ignored) and records a merge only when `gh pr view`
    shows MERGED. The PR-ready reminder fires only when a message's FIRST line starts with
    `PR ready` (case-insensitive); the unit brief now tells agents to open their PR report with
    `PR ready:` and to use the phrase nowhere else (also in session-start, SKILL, roles and PROFILE).
    Merges the reader cannot parse (`bash -lc`, `$(...)`, backticks, `gh -R x pr merge`, sudo) still
    remind (fail open) or are read; a non-zero exit still checks `gh pr view`. Tests cover heredoc,
    quoted and progress-note false positives and these parser misses.
  - ledger-lint (#14): table rows are exempt from the line limit, `<project>:C-NNN` references to another ledger are allowed, a decision written as a bullet gets a message showing the row format, "Updated:" a day behind its last commit warns, and `install-guards.sh` installs a pre-commit hook in a ledger repo that runs the lint (nonzero exit on errors, tested). `profile.md` headings now match the PROFILE template (Owner rules is 11).
  - template gaps (#15). PROFILE gains "Deploy" (with a Deploy-only debt class) and
    "Files with no unit"; ROADMAP a "Release notes draft"; COORDINATION "Pending starts"; new
    `ops-brief.md` and a cross-lane mini-exception in `unit-brief.md`; review-merge and workflow
    gain the Reviewer re-run on fix commits, the contract/logic/UI split above the threshold,
    measured (not self-reported) context and the producer-ledger rule for cross-project items.
  - archive fallback. `archive_session` is refused in all six projects (the app's hook
    rewrites the input). The kit now says: call it; if refused with a rewritten input, call once more
    with exactly that input; if still refused, rename the session "<name> (old)" and add it to ONE
    owner-queue line "Archive finished sessions: <names>". `audit` checks that line and that no
    "(old)" session is still working.
- **0.9.0**: same-session next issue for `per-issue` agents, under strict conditions. The kit
  required a fresh session per issue and archiving after merge, but `archive_session` was refused
  in all six projects, session starts fail while the owner is on Remote Control, and a fresh
  session re-reads every doc for a small issue. The merge notice now has a same-session form,
  `PR #<n> merged. Next: #<m> (same session)`, which the coordinator sends only when `#m` is in the
  same unit, the agent's context (measured with `get_usage` / `check-context.sh`) is under 50% of
  the unit's soft threshold, `#m` is not in a Reviewer-mandatory risk area, and the session has
  done fewer than 3 issues in a row. Without `(same session)` the agent behaves as before. On it,
  the agent renames itself "Agent: <unit> #<m>" and branches fresh from the integration branch.
  `next-guard.sh` / `next-sent.sh` accept the form; docs and templates updated.
- **0.8.0**: agents report on push, the coordinator owns the CI wait. An agent pushed, saw CI
  queued on the single self-hosted runner and ended its turn, "I'll report once CI is green".
  Sessions run only when a message arrives and Auto-fix wakes an agent on CI failure only, so
  the green run woke nobody and the coordinator never heard "PR ready" (the mirror of the
  0.7.0 stall). Now an agent reports "PR ready" as soon as the PR is pushed and the local gate
  (lint and tests) is green, with the head SHA and the CI state then (pending, green or red),
  ending `Context: <k tokens>`; it never waits for CI. Review and CI fixes are reported the
  same way. On every "PR ready" the coordinator starts, in the same turn,
  `scripts/ci-watch.sh <owner/repo> <N> <sha>` with `run_in_background` (new: polls
  `gh pr checks` with a deadline, catches a moved head and a PR with no checks yet, prints one
  line: green / red / stale-head / timeout / no-checks), reviews in parallel, and merges only
  when CI is green on the reported head and the review passed (`--match-head-commit` in the
  merge command); after fixes it starts a new watch. A new hook reminds a registered
  coordinator to start the watch when a "PR ready" reaches it (UserPromptSubmit, and the inbox
  tools); a reminder only, since how messages arrive depends on the host. The 0.7.0 Next hooks
  are unchanged. Updated: the unit, platform and QA briefs, the PROFILE template, `profile.md`,
  `roles.md`, `workflow.md`, `review-merge.md` (step 2: start the CI watch), SKILL.md, the
  `oneoff-builder` agent, the SessionStart agent line, pitfall 32 "Both sides waited for CI".
- **0.7.0**: one issue, one full lifecycle. An agent reported "PR ready, next #50" and ended
  its turn; the coordinator merged and, as `review-merge.md` step 9 then said, told it nothing.
  Agent sessions run only when a message arrives, so both waited and nothing noticed. Now an
  agent takes ONE issue: PR, gate green, "PR ready" ending `Context: <k tokens>`, review fixes
  when told, then it waits and starts nothing new until the coordinator's
  `PR #N merged. Next: <issue | handover | stand by | done>`. The coordinator hands out one
  issue at a time (no more queues of two or three, no "continue without asking") and, in the
  same turn as the merge, reads the author's context (`get_usage`) and sends that message
  (soft limit reached: handover; `per-issue`: done, then archive). Hooks enforce it for a
  registered coordinator: the merge reminder records each merged PR as pending, a PostToolUse
  hook on `SendMessage` / `send_message` clears it when the notice is sent, and a Stop hook
  blocks the end of the turn while any is pending (at most 3 blocks per turn; escape hatch
  `scripts/next-clear.sh` with a reason logged in the ledger; `--handover`/`--add` carry pending PRs across a coordinator rotation). Updated: the briefs, the
  `oneoff-builder` agent, `workflow.md`, SKILL.md, `roles.md`, `profile.md`, the PROFILE
  template, `milestone-start.md`, `principles.md`, pitfall 31.
- **0.6.0**: a coordinator can no longer be lost to the app's "Auto-archive sessions when
  their pull request closes". The app binds every PR a session touches with `gh` (create,
  view, review, merge), so the 0.5.0 rule "unbind the PR after merging" was easy to miss, and
  two coordinators were archived anyway. Now `coordinator-register` (and so `kickoff` and
  `adopt`) reads the app settings and asks the owner to turn `auto_archive_on_pr_close` off,
  recording it in the profile; `audit` checks it again. Sessions are archived by the
  coordinator: after merging a `per-issue` agent's PR it archives that session
  (`archive_session`); a `standing` session is archived only on rotation. `unbind_pr` is kept
  only as the fallback while the setting is still on. A PostToolUse hook reminds a registered
  coordinator to archive the agent after every `gh pr merge`.
- **0.5.0**: all sessions are top-level peers. Whoever starts a session detaches it to the
  top level right away; a replacement is never started by the session it replaces. Agents
  report by message to "Coordinator: <project>" (PR ready, blocked, handover written), and a
  new coordinator tells every live agent its name. A coordinator names itself "Coordinator:
  <project>" at registration, and an old session is renamed "(old)" or archived before its
  replacement takes the name. The coordinator unbinds a PR from its
  session after merging it, so the PR's close does not auto-archive it. Structure test for
  these rules; pitfalls for nested chains and the merging coordinator's auto-archive.
- **0.4.0**: two context thresholds instead of one. Soft (default 250k): finish the current
  issue, take no new one, then rotate. Hard (default 400k, or 75% of the model's window):
  stop at the next safe point and rotate. The handover is written before the session's last
  PR merges. `check-context.sh` reports `ok` / `SOFT` / `HARD` (was `ok` / `ROTATE`) and
  takes `--soft`, `--hard`, `--window` (a small window caps soft at 50%, hard at 75%).
  `per-issue` sessions write no handover file; at hard they write it into the PR. Pitfalls for subagents and the edit guard, and for
  stacked PRs without CI.
- **0.3.0**: plain language first. Procedures live in the skill; commands are shortcuts. The
  skill routes what the owner says to a procedure and lists the points where a human is
  needed. SessionStart recognises a ledger folder and a unit checkout without registration.
- **0.2.0**: core principles plus a per-project profile replace the fixed "lanes + Platform +
  QA" shape, which is now one starting point with its rules in the `saas-multitenant` pack.
  Standard ledger layout with one home per fact; `adopt` and `audit` commands; ledger lint;
  pre-push guard; edit guard for several units; per-issue sessions; integration limits and
  verification debt.
- **0.1.0**: first version, for one repo created from `agent-project-template`.
