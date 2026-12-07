# Roles

Three roles exist in every project. The rest are optional and are switched on in the
project's `PROFILE.md` (see `profile.md` for when each one pays).

## Always

| Role | Kind | Does | Never does |
|---|---|---|---|
| Owner | human | approves the plan and the profile; answers real decisions; approves anything that costs money; releases the units the profile marks owner-released; does non-code tasks (accounts, secrets, billing) | receives status pings or ack-only messages |
| Coordinator | one Claude session | keeps the ledger, roadmap and decisions; writes issues; starts and briefs agents; reviews; on every "PR ready" starts a background CI watch (`scripts/ci-watch.sh`) and merges only on green CI for the reported head; merges into the integration branch, sends the author its merge notice in the same turn (`procedures/review-merge.md` step 9), and archives the `per-issue` agent's session; detaches every session it starts (`sessions.md`); releases the units the profile gives it; deploys its product after the owner approved the release (unless the profile names another deployer); reports to the owner | writes product code (unless the profile says so); does agents' git plumbing; does for an agent what that agent's permissions denied |
| Unit agent | Claude session, `standing` or `per-issue` | owns one unit; one branch and one PR per issue; keeps its gate green; moves what it learns into the unit's docs; reports "PR ready" once per push that needs review (first line starts with `PR ready:`; local gate green, head SHA, CI state; never waiting for CI), by message to "Coordinator: <project>", then waits for the merge notice; one issue at a time | edits another unit's files; merges its own PR; decides anything that costs money |

## Optional

| Role | Kind | Does | Never does |
|---|---|---|---|
| Platform | unit agent | sole owner of shared and root files: CI, build files, workspace files, infra, deploy | product features |
| QA | session per milestone | writes acceptance tests from the exit criteria before the code exists; runs them after merges; gives the milestone verdict | product code |
| Reviewer | read-only subagent `coordinator:reviewer` | independent review of every PR head; verdict, PR, head and ranked findings in at most 17 lines | edits, pushes, comments on GitHub |
| One-off builder | subagent `coordinator:oneoff-builder` | a self-contained task outside any unit's queue (docs, fixtures, an investigation); pushes its own branch and opens a PR | long-lived ownership |

## Why these splits

- **The coordinator keeps its context for coordination.** Its context holds the plan, every
  open issue and every review. Code, logs and git plumbing fill it fast and force an early
  rotation. Where the profile forbids coordinator edits, the guard hook enforces it.
- **Agents report on push; the coordinator owns the CI wait.** A session runs only when a
  message arrives, and a green CI run sends nobody one (Auto-fix wakes an agent on CI failure
  only). An agent that waits for CI before reporting is never woken when CI passes. So the
  agent reports "PR ready" once its local gate is green, with the head SHA and the CI state,
  and the coordinator starts a background watch whose exit wakes it when CI ends.
- **One issue, one full lifecycle.** An agent runs only when a message arrives. It works on the
  one issue it was given, reports "PR ready", and waits; the coordinator's message after the
  merge (`PR #<n> merged. Next: ...`) is what starts its next step. Nothing else wakes it.
- **Sessions are peers, not a tree** (`sessions.md`), so a
  rotation or an archive touches one session only. The price: no turn-end notes, so every
  report is a message to the coordinator by name.
- **Review is independent of the author.** The author's tests encode the author's
  assumptions. Independent review has caught high-severity bugs that CI and dozens of
  author-written tests missed.
- **Platform exists only where shared files hurt.** If PRs do not conflict on root files, the
  role is overhead.
- **QA writes acceptance first.** Tests written from the exit criteria before the code exists
  cannot be bent to fit the implementation.

## Model and effort

The coordinator picks a tier and an effort for every task from its own analysis of the task,
without asking the owner, and writes them in the issue: `Run: <tier>/<effort>, <reason>`. It
holds for sessions, subagents and the Reviewer (the Reviewer's is picked at the review). The
kit names tiers, never models: the coordinator maps a tier to a model its runtime offers when
it starts the agent. Guidance, not rules:

| Tier | Often fits |
|---|---|
| `light` | mechanical or fully specified work: codemods, release bumps, generated docs, probes, re-reviews of a small fix range |
| `standard` | well-specified features and fixes, tests, integrations |
| `strong` | behaviour, contracts, risk areas, unclear causes, design, first reviews of risky or large PRs |

- **Effort** defaults to `medium`; every level the runtime has may be used. Lower for work a
  check proves, higher where a mistake is costly or the reasoning is long.
- **Up one step:** a task that failed or needed an avoidable extra round continues one tier or
  effort higher; update its `Run:` line with the reason.
- **Limits** in the profile win (section 8, "Run limits"). Otherwise only the task decides,
  never how much of the plan's usage limit is left. Extra spending stays the owner's.
- **No such level** in this runtime: use the nearest and record it: `Run: strong/xhigh (ran
  high), <reason>`. Record the same way when the level that really applied is another one.
- **A same-session Next** keeps the session's model and effort: set them for the new issue
  first (below), or give it a fresh session.

How to apply it on Claude Code (tool descriptions, Claude Code docs, and transcripts of
November 2026):

| What | How | What really applies |
|---|---|---|
| Session, at start | `start_session` `model`, `effort` | Capped at the starter's own: of 87 starts that asked `high` from a `medium` session all ran `medium`, with no error; the 2 that asked `low` ran `low`. `model` is "same family or cheaper", anything higher is ignored |
| Session, after the start | `set_session_effort`, `set_session_model`; a level above yours may need the owner's approval | Took effect from the session's next model call, in the running turn, in 3 of 3 raises `medium` to `high`. So for a level above yours: start, raise it at once, alone in its own message (when the app's hook rewrites the input and auto mode refuses, send exactly that input once more); refused: record the real level |
| Subagent | Agent tool `model`, `effort`, passed on every call (this line is the instruction the tool asks for before setting `effort`) | Both override the definition; `effort` survives a resume. `model` confirmed in transcripts; an `effort` other than the parent's is `UNVERIFIED` |
| Agent definition | `agents/*.md` sets neither | Without `model` the agent inherits the coordinator's; without `effort` on another model the session's level is not guaranteed. So pass both |

`get_session` `effort` shows the level that applies. On Antigravity use what `swarm` and
`invoke_subagent` offer (`UNVERIFIED` which levels); without a choice, record what ran.
