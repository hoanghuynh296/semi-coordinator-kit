# The project profile

`coordination/PROFILE.md` in the ledger repo records how *this* project applies the core
principles. It is the only place where the project's working rules are written. Commands and
briefs read it; they do not assume a shape.

It holds the project's choices and overrides only. The defaults below apply without being
written there; a copy of one goes stale when the kit changes.

Write it at kickoff or adoption (template: `templates/PROFILE.md`). Change it when the owner
changes a rule, in the same turn, and log the change in `DECISIONS.md`.

## The choices

### 1. Topology: what a unit is

| Topology | A unit is | Use when |
|---|---|---|
| `single-repo` | a lane: a set of directories in one repo, each agent in its own worktree | one product, one deployable, the parts share a build |
| `multi-repo` | a whole repo, cloned side by side under one workspace folder | parts have different licences, release cycles or consumers; they meet at published artifacts |
| `hybrid` | either, per unit | a multi-repo project where one large repo also needs lanes |

One unit is fine. A project with a single repo and a single agent still gains from the ledger,
issues and independent review.

### 2. Units

For each unit: name, repo and path, what it owns, tools, session mode, its
verification gate, who may release it, and its release rule (groups + safety ceiling).

**Session mode**

| Mode | What it means | Use when |
|---|---|---|
| `standing` | one long-lived session "Agent: <unit>", rotated past the soft context threshold (after its current issue) with a handover note | the unit has a steady queue and work in flight carries context (a long build, a multi-PR feature) |
| `per-issue` | a fresh session for each issue, archived by the coordinator after its PR merges (unless the coordinator sends a same-session Next, below); no handover notes | work is intermittent or each task is self-contained; the unit's docs are good enough to start cold |

A `per-issue` session takes a next issue in the same session only under the strict
same-session rule (`procedures/review-merge.md` step 9; its cap is the Budgets line below).

`per-issue` only works if the unit's `AGENTS.md` and docs carry everything a cold start needs.
If a per-issue agent keeps asking the same questions, fix the docs, not the mode.

In either mode an agent works one issue at a time through its full lifecycle: PR pushed,
local gate green, "PR ready" (head SHA, CI state, ending `Context: <k tokens>`; never waiting
for CI), review and CI fixes, then it waits for the coordinator's
`PR #<n> merged. Next: <issue | handover | stand by | done>`. Never hand out a queue. The
coordinator owns the CI wait: a background `scripts/ci-watch.sh` per "PR ready" (none for a repo
on "Repos without PR CI", section 4 below).

In either mode sessions are top-level peers that report by message (`references/sessions.md`);
this is not a profile choice.

**Gate.** The command (or CI job) that must be green before a PR may merge, plus any manual
check that CI cannot do (for example a browser pass for UI). Write the exact command. Name
the local part (lint and tests the agent runs before "PR ready") and the CI job the
coordinator watches before merging; they may be the same checks.

**Tools.** The optional tool groups each unit's agents keep (`scripts/agent-tools.json`:
`browser`, `ios-simulator`, `semi-design`, `chrome`, `computer-use`, `cloudflare`, `office`,
`docs`, `artifacts`, `desktop-extras`, `connectors`); everything else is off where
the session reads the settings (below). Owner-approved
defaults, written in the unit row's "Tools" cell (an older profile's `Tools:` line under the
table stays valid until its next edit):

| Unit kind | Groups it keeps |
|---|---|
| API, docs, CLI | `none` |
| web UI | `browser semi-design` |
| iOS app | `ios-simulator` |
| deploys to Cloudflare (any kind) | its kind's groups plus `cloudflare` (an API: `cloudflare` alone, not `none cloudflare`) |

Anything else is an owner decision (a `DECISIONS.md` row). One repo has one
`.claude/settings.json`: when several units are lanes of it, pass the union of their groups. The
keys are Claude Code's; that they change nothing for an Antigravity worker is `UNVERIFIED`, so no
saving is claimed there. `install-guards.sh --tools "<groups>" <unit-dir>` merges the rules into the repo's
`.claude/settings.json` (other keys kept, idempotent; what it adds is recorded in
`.claude/lean-tools.lock.json` and only that is ever removed); commit both files through a PR
(a session that already runs keeps its tools until it rotates).
*Where it applies (#91).* A CLI session reads the settings of its own worktree. A desktop worktree
session reads them from the root of the repo's **main checkout**, whatever its worktree holds: the
set applies there only while the main checkout is on a commit that has both files, so
fast-forward it after the merge (dirty or on another branch: the owner queue) and rotate. Without
effect: `disableClaudeAiConnectors` in a desktop session (the app delivers connectors itself;
disconnect one at claude.ai, for the whole account) and `skillOverrides` on a plugin's skills
anywhere (`enabledPlugins` false turns the whole plugin off). `UNVERIFIED` on the desktop: deny
rules for the app's own in-process servers (browser, simulator, computer use, terminal),
`anthropic-skills:*` overrides, the `cloudflare@synced` entry (documented, not run). No desktop
saving is claimed. Bash (`gh`, `git`), the file tools, the session and PR tools and the
coordinator plugin are never turned off.

**Release authority.** `owner` or `coordinator`, per unit. Typical: the owner releases what
users see; the coordinator releases libraries, data and internal tools.

**Release** (column "Release"; older profiles call it "Integration limit", and both stay valid).
The group rule plus the safety ceiling (principle 6), for example "by feature group; ceiling
2 weeks or 15 PRs".
- *Group rule:* the backlog is ordered release groups in `ROADMAP.md`; a group is released when
  complete and verified. **Large** (changes UI or an API, a breaking or visible change, or apps
  must act: migration, new config) is its own group, released whole with migration notes (in a
  library a minor; a major stays the owner's). **Small** (fixes, docs, internal refactors,
  additive changes) rides with the open group or is batched into a patch. **Urgent** (broken
  build in an app, security, data loss, production regression) is a patch at once.
- *Ceiling:* how far the integration branch may run ahead of the last release before new
  feature work in that unit stops. Default 2 weeks or 15 PRs; set it tighter from how much the
  releaser can verify in one sitting. It forces a decision (split the group and release what is
  complete and verified, or finish the group); it never releases by itself.

### 3. Roles (optional ones)

None is mandatory. Add a role when its trigger is true; remove it when it stops paying.

| Role | Add it when |
|---|---|
| Platform (sole owner of shared and root files: CI, build files, infra) | several units edit the same root files and their PRs conflict |
| QA (acceptance tests from exit criteria, verdict on staging) | the product has user-facing flows, a staging environment, and milestones with exit criteria |
| Reviewer (independent, read-only subagent) | always: on every PR and every new head (`merge-pr.sh` merges only with its pass); the profile lists the risk areas that also need a spec review |
| One-off builder (subagent with its own branch and PR) | the default for self-contained one-round work and for every brief while sessions cannot be started (delegation split in `references/sessions.md`; a unit may override it, Budgets) (on Claude Code the guard lets the builder write in its own worktree `<unit>/.claude/worktrees/builder-<name>/`; on Antigravity the coordinator registers with `--no-guard`) |

### 4. Flow

- **Branches:** the integration branch (for example `develop`), the release branch (`main`),
  the merge method (merge commit or squash), and what a release is (a release PR, a tag, a
  published package, a data release). With a `develop` it is always `release/vX.Y.Z` →
  PR into `main` → tag → back-merge; a repo with no `develop` is released by tag.
- **Owner merges:** `Owner approves merges into: none | <branch>, ...`. Default `none`: the
  coordinator merges on green CI and a passed review, and the owner approves releases only
  (an owner asked about every merge becomes a rubber stamp and a queue). A named branch makes
  `merge-pr.sh` refuse merges into it until the owner said yes (`--owner-approved`). The
  coordinator never asks the owner about a merge the line does not name.
- **Repos without PR CI:** `- Repos without PR CI: none | owner/a, owner/b.`, that label at the
  start of the line, plain `owner/repo` items. Only the owner decides it (a `DECISIONS.md` row).
  `merge-pr.sh --ledger` merges a listed repo with no checks when GitHub has no workflow run for
  the head; the coordinator then runs the unit's full gate command on the head instead of a CI
  watch (`procedures/review-merge.md` step 2). A status-based CI outside GitHub Actions that has
  not reported yet is not seen, so do not list such a repo.
- **Cadence:** `milestone` (work is planned in milestones with exit criteria and closed with a
  demo) or `continuous` (an ordered backlog per unit; release when the gate and the owner say
  so). A project may use milestones for one unit and a continuous backlog for another.

### 5. Contracts between units

Where units meet: the artifact (schema, package, data release), where its version is pinned, and
the test or CI job that checks it (see `packs/artifact-contracts.md`). Omit with one unit.

### 6. Review rules

- The Reviewer runs on every PR and every new head, whatever its size; no profile turns it off.
- Risk areas (they also get a spec review before the work, `ticket.md`). Typical:
  auth, permissions, money, data deletion, tenancy, secrets, contract changes, anything that
  controls hardware.
- Which checklists apply: always `review-checklist.md`, plus the packs the project uses.

### 7. Coordinator edit policy

What the coordinator session may edit outside the ledger (the guard hook enforces it). The
default is planning files only. In a very small project the owner may let the coordinator
write code; then say so in the profile and register without the guard.

### 8. Budgets

Context thresholds for rotation, report length, run limits, ledger size budget. Defaults:
agents soft 250k, hard 400k (or 75% of the model's context window, whichever is lower); the
coordinator soft 250k, hard 450k on any model and window (a coordinator's context grows with every merge and message, so it rotates on tokens, not on window size; `check-context.sh` uses them for a
`Coordinator: …` session or `--role coordinator`); reports in 6
lines, `COORDINATION.md` at most 80 lines. Thresholds may differ per model. For a small
window, soft is capped at 50% and hard at 75% of it (a 200k window: soft 100k, hard 150k).
Same-session cap: 175k by default (a `per-issue` agent takes a next issue in the same session
only under it; section 3). A Budgets line overrides it.
Delegation: the default split between subagent and session is in `references/sessions.md`
("Subagent or session"); one line per unit overrides it, in the unit table's Session column or
here (`Delegation: <unit>: sessions only` or `subagent for <kinds>`).

**Run limits.** The coordinator picks tier and effort per task (`references/roles.md`, "Model and
effort"), so the profile names no model per unit or role. Only a project's own limit goes here:
`Run limits: none`, or for example `<unit>: at least standard; <unit>: Antigravity not used`. An
older profile's model column, `Model per runtime` cells or "Models per task type" line stay
valid as that project's limits until its next edit.

- **Soft:** do not stop mid-task. The session finishes its current issue (PR, gate green),
  takes no new one, writes its handover, and is replaced after that PR. The coordinator sends
  it no new issues.
- **Hard:** the session stops at the next safe point (commit, push), writes a full handover
  (done, left in order, decisions, commands to re-run, traps) and reports "blocked: rotate".
- Why two: one threshold that stops a session mid-task makes the fresh session re-read
  everything, which costs more than it saves. The hard one is the safety margin.

`check-context.sh --profile <ledger>` reads soft and hard per role from this section (a
coordinator is a `Coordinator: …` session or `--role coordinator`) and reports `ok`, `SOFT` or
`HARD` with the threshold it used (`334k / soft 250k: SOFT`). Write each value as a number with
a `k` or `m` suffix after the word `soft` or `hard`, and name the role (`Coordinator: soft 250k,
hard 450k`); a bullet without a role word is about agents. `--soft <n> --hard <n> [--window
<n>]` override it. One run applies one window: run it once per model group when they differ.

**Token economy.** The general rules are in `references/token-economy.md`. The profile adds
what is specific: the local test commands and scope, and the
"Known" list every brief carries (flaky tests, tool limits, ports, accounts). The token
audit (`procedures/token-audit.md`) measures and updates both: general findings go into the
plugin, project findings into this section.

### 9. Deploy

Where prod runs, which checkout and branch is deployed, and who deploys. Default: the product's
coordinator deploys, only after the owner approved the release; a profile may name another
deployer (the owner, a named ops agent, CI). A red smoke test after a deploy stops the work and
is reported to the owner; there is no automatic rollback, and rolling back is the owner's call
unless the profile says otherwise. Deploy-only items no gate can check are merged as `UNVERIFIED` and kept as their own
debt class "Deploy-only" in `ROADMAP.md`, cleared by whoever deploys. Omit if nothing is deployed.

### 10. Files with no unit

Root and tooling files that belong to no unit (`.claude/**`, `.vscode/**`, `README.md`,
`OWNERSHIP.md`): name an owner for each, so a change has an issue and a unit to go to.

### 11. Owner rules

The owner's standing rules, each written once: language, spending approval, what only the
owner decides, how the owner wants to be asked. Machine-specific rules (a work window on one
laptop, a local auth trick) do not go here; they stay in that machine's memory.

## Starting points

Pick the closest one, then adjust. They are examples, not modes.

| Project | Topology | Units and sessions | Optional roles | Cadence | Packs |
|---|---|---|---|---|---|
| SaaS product in one repo | single-repo | lanes (api, web, ...), standing | Platform, QA, Reviewer | milestone | `saas-multitenant`, `ui-product` |
| Family of products that feed each other | multi-repo | one unit per repo; standing where a queue exists, per-issue elsewhere | Reviewer | continuous, releases per unit | `artifact-contracts`, `ui-product` where there is UI |
| One small repo | single-repo | one unit, per-issue | Reviewer | continuous | none |
| Knowledge base or data repo | multi-repo or single | per-issue | Reviewer for generated data and citations | continuous | `artifact-contracts` |
| Library with consumers | single-repo | one or two lanes, standing | Reviewer on public API changes | milestone per version | `artifact-contracts` |

## Changing the profile

A profile is expected to change. Review it when: a unit's agent idles often (switch to
`per-issue`), PRs conflict on shared files (add Platform), a release needs a huge review (tighten
the safety ceiling or split the group), the ledger lint keeps failing (the state is in the wrong file), or the
owner adds a rule. Change one thing, log it in `DECISIONS.md`, and tell the affected agents in
their next batched message.
