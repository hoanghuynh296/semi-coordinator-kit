   **Gate:** the profile's gate is green for this head: the local part from evidence you looked
   at (or ran in a scratch worktree, never the agent's checkout), CI from the watch for the
   reported head, never from the report alone. A gate nobody ran is not green; a skipped test is
   not a pass (look at the test count).
---
3. **Scope.** The diff stays inside the unit's ownership and the issue's scope; else send it back.
