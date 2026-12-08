# Pack: product with a user interface

Switch on in the profile for any unit whose changes a user sees in a browser or an app.

## Checklist (adds to the core checklist)

- The issue says `Draft: required` → the PR links the owner's approval (the issue's
  `Draft approved: <date>` comment) and contains no `_draft` route or draft fixtures. No
  approval → send it back; the build does not merge on an unapproved draft.
- The change was opened in a browser, or is marked `UNVERIFIED: browser`.
- Empty, loading and error states exist.
- Narrow viewport is usable or deliberately read-only.
- No console errors on the changed screens.
- Focus and keyboard, on each changed screen with something to press or type in:
  - Every action works without a mouse, in the order the eye reads; nothing traps focus except
    an open dialog.
  - The focused element is always visible, and not under a sticky bar.
  - A dialog, menu or drawer takes focus when it opens; Escape closes it and focus returns to what
    opened it. A dialog keeps focus inside and the page behind it out of reach.
  - Focus is not lost when its element goes away (delete, submit, next step, page change), and an
    update in the background does not move it or the cursor.
  - Enter does what the form suggests, once: not while an input method composes a word, not twice on
    a slow network. Shortcuts stay off while someone types.
  - Every control has a name, icon buttons too. An error is tied to its field, focus goes to the
    first wrong field, and a result shown without moving focus is announced.
- Text is in all shipped languages; no hard-coded colours or one-off components where the
  design system has one.

## Rule: UI is verified by using it

Unit tests and a green build do not show that a screen works. Each UI unit's gate has two
parts:

1. **Automated:** lint, type check, unit tests, and (when the project has it) a small
   end-to-end smoke over the main flow against mock or seeded data.
2. **Manual pass:** someone opens the changed screens and uses them. The profile says who
   (coordinator, QA, owner) and when (per PR, or once per release over everything merged
   since the last one).

A PR merged without its manual pass is noted `UNVERIFIED: browser` and goes on the
verification debt list in `ROADMAP.md`. Releasing by group and the safety ceiling in the profile keep that list
short enough to check in one sitting.

## Rule: a draft before the build

A new screen is approved by the owner as a draft before it is built for real (so the owner sees
and corrects it before build time is spent). The draft is real app code with mock data, so nothing is
redrawn later. The project's own standard (for Semi Group: `handbook/standards/ui-drafts.md`
in the group ledger) gives the route, fixtures, viewports and checks; this pack gives the
coordination around it.

- **When.** Every task issue of a UI unit carries `Draft: required` or `Draft: not needed`
  (`templates/task-issue.md`). Rule: a new screen or page, a layout change of an existing page,
  or a flow of several steps → `required`. Copy, bug, spacing or token fixes, design-system
  syncs and changes that follow an approved draft → `not needed` (rule-based, not asked).
- **Ask first.** Where the rule says `required` (a draft is possible), the coordinator
  does not decide `Draft:` alone. Before it starts the agent it ends its turn asking the owner
  whether to make a draft to preview, with two `wrap_up` actions, labels in the owner's language
  from the profile (Vietnamese: **[Làm nháp]** / **[Bỏ qua nháp]**; plain-text question where
  `wrap_up` does not exist). Several such issues in one round: one message. The answer sets the
  issue's line in the same turn the agent is started: [Làm nháp] → `Draft: required`; [Bỏ qua
  nháp] → `Draft: not needed` and a note "draft skipped by owner". Skipped: the brief has no
  draft phase, the agent builds and opens the PR, and review needs no `Draft approved` comment.
- **Phase 1, draft (agent).** The agent builds the screens on a route no menu links to (a
  `_draft` route) with typed mock fixtures, every state switchable, and runs the draft on its
  worktree's own dev server (offset port, the group's `dev-servers.md`), kept up while the owner
  reviews. If the screen needs a login, it gives a fictional seeded account (never a real or
  production one). It reports to the coordinator by message. The FIRST line starts with
  `Draft ready:` (issue number), then the draft URL, the login if any, what is mocked, and
  `Context: <k tokens>`; no screenshot files by default. Then it ends its turn with two
  `wrap_up` actions, labels in the owner's language from the profile (Vietnamese: **[Gửi ảnh]**
  and **[Duyệt]**); where `wrap_up` does not exist, plain text asking the same. A local URL does
  not open away from the Mac mini: when the owner is away, screenshots are the default. A draft
  PR, if one is opened, is never merged as it is.
  - **[Gửi ảnh]:** the agent sends three screenshots per screen with `SendUserFile`
    (`<screen>-desktop.png`, `<screen>-ipad.png`, `<screen>-iphone.png`, plus key states; saved
    outside the worktree: untracked shots stop it being pruned; the group's worktree standard,
    if any).
  - **[Duyệt]:** the agent stops its draft server and reports the approval to the coordinator.
- **Phase 2, owner review.** The owner answers in the agent's session or to the coordinator:
  approve, or change requests. Change requests go to the agent, which edits the draft (same URL)
  and reports `Draft ready:` again with the two buttons. On approval (**[Duyệt]**) the
  coordinator comments `Draft approved: <YYYY-MM-DD>` on the issue (with a link to the owner's
  words, or "in chat"), notes it in the unit's row of `COORDINATION.md`, and sends the agent
  `Next: build #<n> (same session)`. The coordinator never approves a draft itself.
- **Phase 3, build (same agent, same issue).** The build of the same issue is not a next issue:
  `Next: build #<n> (same session)` is an exception to the same-session rule (its cap, the
  "no session can be started" condition and the 3-in-a-row count do not apply; context
  thresholds do). The agent keeps the draft's components, replaces the fixtures with the real
  data, adds tests and navigation, stops the draft server before the build starts, deletes the `_draft` route and its fixtures in the same PR,
  and reports "PR ready" as usual. A change beyond the approved draft goes back to the owner
  as a new `Draft ready:`, never straight into the PR.
- **Waiting.** `Draft ready` is a waiting state like `PR ready`: the agent's turn may end
  after it is sent, and an agent-side Stop hook (issue #10) accepts it as the report for the
  turn.

## The manual pass

- Run from a clean checkout of the branch under test, in a sandbox: mock devices, seeded or
  fictional data, no real customers, no production credentials, nothing that can send, print,
  charge or switch hardware.
- For each changed flow: the normal path, an empty state, an error state, and a narrow
  (phone) viewport.
- Check the browser console for errors.
- Record what was checked and what was not, in the PR or the release notes.

## PR requirements

- The PR body carries a short checklist of what to click, written by the author.
- New or changed user-facing text exists in every language the product ships.
- The project's design-system and lint rules pass.

## Release notes for the owner

When the owner releases the unit: what changed in plain words, three to six steps to try per
flow, what was verified and how, what is still `UNVERIFIED` and why (for example "needs the
real device", "needs an app we do not have on this machine").
