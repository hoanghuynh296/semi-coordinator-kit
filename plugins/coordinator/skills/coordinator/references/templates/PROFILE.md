# {{PROJECT_NAME}}: project profile

This project's choices only. Kit defaults apply to everything not written here; they are in the
kit's `references/profile.md` and are not copied here. Change this file when a rule changes, and
log the change in `DECISIONS.md`.

Last reviewed: {{DATE}}

## 1. Topology

<single-repo | multi-repo | hybrid>. <One line: why.>

## 2. Units

| Unit | Repo / path | Owns | Tools | Session | Gate (must be green to merge) | Released by | Release |
|---|---|---|---|---|---|---|---|
| <name> | <owner/repo or dir/**> | <what> | <none, or groups kept> | <standing or per-issue> | <CI check that must be green, e.g. CI `tests` green; manual check if any> | <owner or coordinator> | <by feature group; ceiling 2 weeks or 15 PRs> |

Kit defaults apply (session names, reporting, release groups, tool groups per unit kind).
Overrides: none.

## 3. Roles

| Role | On? | Who / how |
|---|---|---|
| Owner | yes | {{OWNER}} |
| Coordinator | yes | session "Coordinator: {{PROJECT_NAME}}" |
| Platform | <yes or no> | <unit and what it owns, or why not needed> |
| QA | <yes or no> | <per milestone, or why not needed> |

Reviewer and one-off builder: kit defaults apply.

## 4. Flow

- Integration branch: `<develop>`. Release branch: `<main>`. Merge method: <merge commit or squash>.
- Repos without PR CI: none.
  (Only the owner decides this line, logged in `DECISIONS.md`; plain `owner/a, owner/b`.)
- Owner approves merges into: none.
  (Name branches, `main, develop`, only when the owner wants to approve each merge into them.)
- App setting `auto_archive_on_pr_close`: off (checked <date>).
- A release is: <release PR into main | tag | published package | data release>, per unit if they differ.
- Cadence: <milestone | continuous>.
- Hotfix: <branch from the release branch, PR into it, then back-merge>.

## 5. Contracts between units

| Producer → consumer | Artifact | Pinned in | Checked by |
|---|---|---|---|
| <unit → unit> | <schema, package, data release> | <file> | <test or CI job> |

<Delete this section if there is one unit.>

## 6. Review

- Reviewer mandatory for: <risk areas, e.g. auth, money, contract or lock changes, hardware control>.
- Checklists: core + packs <list: saas-multitenant, artifact-contracts, ui-product>.
- Manual checks the gate does not cover: <e.g. browser pass per release by the coordinator>.

## 7. Coordinator edit policy

Beyond the ledger, the coordinator edits in the units only: <e.g. docs/PLAN.md, docs/adr/**>.

## 8. Budgets

Kit defaults apply (context thresholds, report length, ledger size, delegation split in
`references/sessions.md`, token economy).

- Overrides: none.
  (One bullet per override, e.g. `- Delegation: <unit>: sessions only`; a context threshold
  names the role, `soft` or `hard`, and a number with `k`.)
- Run limits: none.
- Local gate per issue: <fast gate command; how to run one spec>.
- Known (copied into every brief): <flaky tests, tool limits, ports, accounts, or none>.

## 9. Deploy

- Where prod runs: <host / platform / URL>; deployed checkout and branch: <repo, branch>.
- Smoke after a deploy: <what is checked>.

Kit defaults apply (who deploys, approval first, rollback, `Deploy-only` debt). Overrides: none.

<Delete this section if nothing is deployed.>

## 10. Files with no unit

Root and tooling files that belong to no unit, with an owner for each:
<.claude/**, README.md, ...: unit | coordinator | owner>.

## 11. Owner rules

- Language: <the owner is addressed in ...; agents, code and docs use ...>.
- Only the owner decides: <releases of ..., secrets, going public, ...>.
- <Other standing rules the kit does not already state, each once, or delete.>
