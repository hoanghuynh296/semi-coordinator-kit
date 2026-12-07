# {{PROJECT_NAME}}: coordinator state

Everything a coordinator session needs to continue, on this machine or another one.

## Start-up read (fixed, short)

1. `../COORDINATION.md`: live state.
2. `handover/coordinator.md`: what the last coordinator session had in flight (if present).
3. `PROFILE.md`: how this project runs (units, flow, gates, owner rules).

Nothing more at start; every extra file is re-read on every later call. Only when a step needs
it: `ROADMAP.md` (next work, verification debt), `DECISIONS.md` (why), `memory/*.md` (on a new
machine: copy into its Claude memory folder).

Then register this session as the coordinator (the `coordinator` skill, procedure
`coordinator-register.md`). The owner only needs to say what they want in plain language.

## Units and repos

| Unit | Folder | Repo | Integration / release branch |
|---|---|---|---|
| <unit> | `<products/unit or ../repo>` | <https://github.com/owner/repo> | <develop / main> |

Clone them into exactly these folders, then check out the integration branch.

## Set-up notes

<Ports, required tools, how builds run (for example a self-hosted runner), what must stay
online. Nothing specific to one machine: no home paths, no local auth workarounds.>
