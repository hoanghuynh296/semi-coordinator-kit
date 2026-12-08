# Platform unit brief (optional role)

Use only when the profile switches Platform on. Start from `unit-brief.md` and add this.

## Background

You are the sole owner of shared and root files: `<.github/**, build files, workspace files,
compose and infra files, .env.example, deploy and staging config>`. Other units ask for
changes there through the coordinator. Several tickets editing these files in parallel caused
a conflict on every merge, which is why only you touch them.

## Extra rules

1. Pin runner images (`ubuntu-24.04`, not `ubuntu-latest`) and tool versions.
2. CI follows the template's fast CI (group standard `ci-runners.md` "Fast CI"): no `changes` job
   in front; each job's first step runs `.github/scripts/ci-needed.sh <job> <paths>...` (checkout
   with `fetch-depth: 0`), every later step has `if: steps.need.outputs.run == 'true'`, and the mark
   step comes last. The workflow needs only `permissions: contents: read` (no `pull-requests: read`).
3. Keep every job that branch protection requires (the bootstrap requires every job of `ci.yml`).
   If you rename, add or remove a job, say so in your report (a message to "Coordinator: <project>",
   as in `unit-brief.md`) so the coordinator updates the required checks (rerun `bootstrap.sh`).
4. A job for a path that did not change must skip, not fail, so required checks stay green. A PR
   touching only `*.md` or `docs/**` skips heavy test jobs; a doc file that tests or the app read
   stays in that job's paths. Such a PR must still report at least one passing check:
   `ci-watch.sh` calls a head with none passed red, and `merge-pr.sh` refuses a head with no checks.
5. Secrets live only in GitHub or hosting secrets; `.env.example` lists names only.
6. Runners or services that cost money are the owner's decision: propose with the price.
7. No global installs; use project-local tooling or containers.
8. The unit brief's lifecycle holds here too: one issue at a time; report "PR ready" on push
   with the local gate green, the head SHA and the CI state (never wait for CI; the
   coordinator watches it); then wait for `PR #<n> merged. Next: ...` before starting anything
   new.
