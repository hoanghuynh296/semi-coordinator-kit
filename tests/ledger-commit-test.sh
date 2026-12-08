#!/usr/bin/env bash
# ledger-commit.sh against a ledger clone of a local bare repo: lint errors stop it, a clean
# change is committed, rebased and pushed with one line of output, conflicts and refused
# pushes leave the commit local with their own exit codes.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scripts="$root/plugins/coordinator/scripts"
w="$root/tests/.work/ledger-commit"; rm -rf "${w:?}"; mkdir -p "$w"
export GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com \
  GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com

pass=0; failn=0
ok()  { pass=$((pass+1)); echo "PASS $1"; }
bad() { failn=$((failn+1)); echo "FAIL $1"; [[ -n "${2:-}" ]] && printf '%s\n' "$2"; return 0; }
# run <dir> <msg>: sets out and rc
run() { rc=0; out="$(bash "$scripts/ledger-commit.sh" "$1" "$2" 2>&1)" || rc=$?; }
# expect <name> <rc> <needle>
expect() {
  if [[ $rc -eq $2 && "$out" == *"$3"* ]]; then ok "$1"; else bad "$1 (rc $rc, want $2, needle '$3')" "$out"; fi
}
lines() { printf '%s\n' "$out" | wc -l | tr -d ' '; }

# A bare origin with a fresh ledger on main, and a clone that tracks it.
setup() {
  local n="$1"
  git init -q --bare -b main "$w/$n.git" 2>/dev/null || { git init -q --bare "$w/$n.git"; git -C "$w/$n.git" symbolic-ref HEAD refs/heads/main; }
  bash "$scripts/init-ledger.sh" "$w/$n-seed" --name Demo --owner someone >/dev/null
  git -C "$w/$n-seed" init -q
  git -C "$w/$n-seed" checkout -q -b main 2>/dev/null || true
  git -C "$w/$n-seed" add -A && git -C "$w/$n-seed" commit -q -m seed
  git -C "$w/$n-seed" push -q "$w/$n.git" main
  git clone -q "$w/$n.git" "$w/$n"
}

# 1. clean change: committed, pushed, one line
setup a
echo "- note one" >> "$w/a/coordination/ROADMAP.md"
echo "new" > "$w/a/coordination/extra.md"
run "$w/a" "ledger: note"
expect "clean change is pushed" 0 "pushed to origin/main (2 file(s), 1 warning(s))"
[[ "$(lines)" == 1 ]] && ok "success prints one line" || bad "success prints one line" "$out"
[[ "$(git -C "$w/a.git" log -1 --format=%s main)" == "ledger: note" ]] && ok "origin has the commit" || bad "origin has the commit"
[[ -z "$(git -C "$w/a" status --porcelain)" ]] && ok "tree clean after" || bad "tree clean after"

# 2. nothing to commit
run "$w/a" "ledger: again"
expect "nothing to commit" 0 "nothing to commit; origin/main up to date"

# 3. deleted file is committed too
rm "$w/a/coordination/extra.md"
run "$w/a" "ledger: drop extra"
expect "deletion is pushed" 0 "pushed to origin/main (1 file(s)"
[[ -z "$(git -C "$w/a.git" ls-tree main coordination/extra.md)" ]] && ok "deletion on origin" || bad "deletion on origin"

# 4. lint errors: only errors printed, nothing committed
before="$(git -C "$w/a" rev-parse HEAD)"
echo "- agent session local_5f0940bb is busy" >> "$w/a/COORDINATION.md"
run "$w/a" "ledger: broken"
expect "lint errors stop it" 1 "lint failed; nothing committed"
[[ "$out" == *"error:"*"session id"* && "$out" != *"warning:"* ]] && ok "only error lines printed" || bad "only error lines printed" "$out"
[[ "$(git -C "$w/a" rev-parse HEAD)" == "$before" && -z "$(git -C "$w/a" diff --cached --name-only)" ]] \
  && ok "nothing committed or staged on lint error" || bad "nothing committed or staged on lint error"
git -C "$w/a" checkout -q -- COORDINATION.md

# 5. remote moved on (other file): rebased, then pushed
git clone -q "$w/a.git" "$w/a2"
echo "- from elsewhere" >> "$w/a2/coordination/DECISIONS.md"
git -C "$w/a2" commit -qam "other" && git -C "$w/a2" push -q
echo "- note two" >> "$w/a/coordination/ROADMAP.md"
run "$w/a" "ledger: note two"
expect "rebases on a moved remote and pushes" 0 "pushed to origin/main (1 file(s)"
[[ "$(git -C "$w/a.git" log -2 --format=%s main | tr '\n' ' ')" == "ledger: note two other " ]] \
  && ok "history is linear" || bad "history is linear" "$(git -C "$w/a.git" log --oneline main)"

# 6. conflict: rebase aborted, commit kept locally, exit 3
git -C "$w/a2" pull -q
echo "- theirs" >> "$w/a2/coordination/ROADMAP.md"
git -C "$w/a2" commit -qam "theirs" && git -C "$w/a2" push -q
echo "- ours" >> "$w/a/coordination/ROADMAP.md"
run "$w/a" "ledger: ours"
expect "conflict exits 3" 3 "is committed locally, not pushed"
[[ ! -d "$w/a/.git/rebase-merge" && ! -d "$w/a/.git/rebase-apply" ]] && ok "rebase aborted" || bad "rebase aborted"
[[ "$(git -C "$w/a" log -1 --format=%s)" == "ledger: ours" ]] && ok "local commit kept" || bad "local commit kept"
git -C "$w/a" reset -q --hard origin/main; git -C "$w/a" pull -q

# 7. earlier unpushed commit (nothing staged): pushed now
echo "- local only" >> "$w/a/coordination/DECISIONS.md"
git -C "$w/a" commit -qam "local only"
run "$w/a" "ledger: unused"
expect "earlier unpushed commit is pushed" 0 "pushed to origin/main (1 earlier commit(s)"

# 8. push refused: exit 4
printf '#!/bin/sh\necho refused by test >&2\nexit 1\n' > "$w/a.git/hooks/pre-receive"; chmod +x "$w/a.git/hooks/pre-receive"
echo "- refused" >> "$w/a/coordination/ROADMAP.md"
run "$w/a" "ledger: refused"
expect "refused push exits 4" 4 "push to origin/main failed"
rm "$w/a.git/hooks/pre-receive"

# 9. no upstream: commit only
bash "$scripts/init-ledger.sh" "$w/solo" --name Solo >/dev/null
git -C "$w/solo" init -q
run "$w/solo" "ledger: first"
expect "no upstream commits only" 0 "committed; not pushed: no upstream"

# 10. with the pre-commit hook from install-guards
setup h
bash "$scripts/install-guards.sh" "$w/h" >/dev/null
echo "- hooked" >> "$w/h/coordination/ROADMAP.md"
run "$w/h" "ledger: hooked"
expect "works with the ledger-lint pre-commit hook" 0 "pushed to origin/main"

# 11. usage and bad dir
rc=0; out="$(bash "$scripts/ledger-commit.sh" "$w/a" 2>&1)" || rc=$?
expect "missing message is usage" 2 "Usage"
run "$w/nope" "x"
expect "missing dir" 2 "not found"
plain="$(mktemp -d "${TMPDIR:-/tmp}/ledger-commit-plain.XXXXXX")"; run "$plain" "x"
expect "not a git repo" 2 "not a git repository"; rm -rf "${plain:?}"

# 12. ledger inside a product repo: product code and unrelated files stay out of the commit
setup p
mkdir -p "$w/p/src" "$w/p/handbook"
echo "code" > "$w/p/src/app.js"; echo "guide" > "$w/p/handbook/a.md"
git -C "$w/p" add src handbook && git -C "$w/p" commit -qm "product" && git -C "$w/p" push -q
echo "changed code" >> "$w/p/src/app.js"
echo "scratch" > "$w/p/other-session.txt"
echo "- ledger only" >> "$w/p/coordination/ROADMAP.md"
run "$w/p" "ledger: only ledger"
expect "only ledger paths are committed" 0 "pushed to origin/main (1 file(s), 1 warning(s), 2 other change(s) left unstaged)"
[[ "$(git -C "$w/p.git" show --name-only --format= main | tr '\n' ' ')" == "coordination/ROADMAP.md " ]] \
  && ok "commit holds the ledger file only" || bad "commit holds the ledger file only" "$(git -C "$w/p.git" show --stat main)"
st="$(git -C "$w/p" status --porcelain)"
[[ "$st" == *" M src/app.js"* && "$st" == *"?? other-session.txt"* ]] \
  && ok "product change and untracked file left as they were" || bad "product change and untracked file left as they were" "$st"

# 13. extra path argument is included
echo "more guide" >> "$w/p/handbook/a.md"
echo "- with handbook" >> "$w/p/coordination/ROADMAP.md"
rc=0; out="$(bash "$scripts/ledger-commit.sh" "$w/p" "ledger: with handbook" handbook/ 2>&1)" || rc=$?
expect "extra path is committed" 0 "pushed to origin/main (2 file(s), 1 warning(s), 2 other change(s) left unstaged)"
[[ "$(git -C "$w/p.git" show --name-only --format= main | sort | tr '\n' ' ')" == "coordination/ROADMAP.md handbook/a.md " ]] \
  && ok "commit holds ledger and handbook" || bad "commit holds ledger and handbook" "$(git -C "$w/p.git" show --stat main)"

# 14. nothing in the ledger paths, other changes present
run "$w/p" "ledger: none"
expect "nothing to commit names the other changes" 0 "up to date (2 other change(s) left unstaged)"

# 15. oversized handover notes and old finished lines (#148) block only the commit that changes them
old_commit() { GIT_AUTHOR_DATE="2020-01-01T12:00:00" GIT_COMMITTER_DATE="2020-01-01T12:00:00" git -C "$1" commit -q --no-verify -m "$2"; }
# dirty <name>: a ledger whose committed state holds an oversized note and an old finished line
dirty() {
  setup "$1"
  for i in $(seq 1 151); do echo "- line $i"; done > "$w/$1/coordination/handover/web.md"
  echo "- web PR 12 merged" >> "$w/$1/COORDINATION.md"
  git -C "$w/$1" add -A && old_commit "$w/$1" old && git -C "$w/$1" push -q
}
unstaged() { [[ -z "$(git -C "$1" diff --cached --name-only)" ]]; }
note_err="error: coordination/handover/web.md: 15"
line_err="error: COORDINATION.md:"
done_line='/web PR 12 merged/d'

dirty m
echo "- new" >> "$w/m/coordination/ROADMAP.md"
run "$w/m" "ledger: roadmap only"
expect "unchanged violations do not block a ROADMAP commit" 0 "pushed to origin/main (1 file(s), 3 warning(s)"
echo "A note." >> "$w/m/COORDINATION.md"
head="$(git -C "$w/m" rev-parse HEAD)"
run "$w/m" "ledger: edit ledger"
expect "editing a ledger with an old finished line blocks" 1 "$line_err"
[[ "$out" != *"$note_err"* ]] && unstaged "$w/m" && [[ "$(git -C "$w/m" rev-parse HEAD)" == "$head" ]] \
  && ok "unchanged note is no error; nothing staged or committed" || bad "unchanged note is no error; nothing staged" "$out"
git -C "$w/m" checkout -q -- COORDINATION.md
echo "- more" >> "$w/m/coordination/handover/web.md"
run "$w/m" "ledger: edit note"
expect "editing an oversized note blocks" 1 "$note_err"
unstaged "$w/m" && ok "nothing staged after the note error" || bad "nothing staged after the note error"
git -C "$w/m" checkout -q -- coordination/handover/web.md
mv "$w/m/coordination/handover/web.md" "$w/m/coordination/handover/api.md"
git -C "$w/m" add -A
run "$w/m" "ledger: rename note"
expect "a renamed oversized note blocks under its new name" 1 "error: coordination/handover/api.md"
git -C "$w/m" reset -q --hard
rm "$w/m/coordination/handover/web.md"
run "$w/m" "ledger: drop note"
expect "deleting the oversized note passes" 0 "pushed to origin/main (1 file(s)"
sed -i.bak "$done_line" "$w/m/COORDINATION.md"; rm "$w/m/COORDINATION.md.bak"
run "$w/m" "ledger: drop line"
expect "deleting the old finished line passes" 0 "pushed to origin/main (1 file(s)"
echo "- web PR 13 merged" >> "$w/m/COORDINATION.md"
run "$w/m" "ledger: new line"
expect "a new finished line passes" 0 "pushed to origin/main"

# an edit restarts the age; a #ref keeps the line
dirty e
sed -i.bak 's/web PR 12 merged$/web PR 12 merged, deploy green/' "$w/e/COORDINATION.md"; rm "$w/e/COORDINATION.md.bak"
run "$w/e" "ledger: edit line"
expect "editing the finished line restarts its age" 0 "pushed to origin/main"
echo "- api merged, next #51" >> "$w/e/COORDINATION.md"
git -C "$w/e" add -A && old_commit "$w/e" ref
echo "A note." >> "$w/e/COORDINATION.md"
run "$w/e" "ledger: ref"
expect "an old line with a #ref is not flagged" 0 "pushed to origin/main"

# the pre-commit hook judges the staged files
hook() { rc=0; out="$(git -C "$1" commit -q -m "$2" 2>&1)" || rc=$?; }
dirty k
bash "$scripts/install-guards.sh" "$w/k" >/dev/null
echo "- unstaged" >> "$w/k/coordination/handover/web.md"
echo "- new" >> "$w/k/coordination/ROADMAP.md"; git -C "$w/k" add coordination/ROADMAP.md
hook "$w/k" clean
expect "hook: an unstaged violation next to a staged clean file passes" 0 ""
echo "A note." >> "$w/k/COORDINATION.md"; git -C "$w/k" add COORDINATION.md
hook "$w/k" line
expect "hook: a staged old finished line refuses" 1 "$line_err"
git -C "$w/k" reset -q; git -C "$w/k" checkout -q -- COORDINATION.md coordination/handover/web.md
git -C "$w/k" rm -q coordination/handover/web.md
hook "$w/k" drop-note
expect "hook: deleting the oversized note passes" 0 ""
sed -i.bak "$done_line" "$w/k/COORDINATION.md"; rm "$w/k/COORDINATION.md.bak"; git -C "$w/k" add COORDINATION.md
hook "$w/k" drop-line
expect "hook: deleting the old finished line passes" 0 ""

# a code-only commit in a single-repo ledger
dirty s
bash "$scripts/install-guards.sh" "$w/s" >/dev/null
echo "code" > "$w/s/app.js"; git -C "$w/s" add app.js
hook "$w/s" code
expect "hook: a code-only commit passes" 0 ""

# the ledger in a subdirectory: names are mapped to it
git init -q "$w/sub"
bash "$scripts/init-ledger.sh" "$w/sub/ledger" --name Sub >/dev/null
for i in $(seq 1 151); do echo "- line $i"; done > "$w/sub/ledger/coordination/handover/web.md"
run "$w/sub/ledger" "ledger: sub"
expect "subdirectory ledger: the oversized note blocks" 1 "$note_err"

# a failing list command refuses, in both gates
mkdir -p "$w/shim"; real="$(command -v git)"
cat > "$w/shim/git" <<SHIM
#!/bin/sh
for a in "\$@"; do [ "\$a" = "\$FAIL_GIT" ] && exit 128; done
exec "$real" "\$@"
SHIM
chmod +x "$w/shim/git"
setup g
echo "- new" >> "$w/g/coordination/ROADMAP.md"
rc=0; out="$(FAIL_GIT=--untracked-files=all PATH="$w/shim:$PATH" bash "$scripts/ledger-commit.sh" "$w/g" x 2>&1)" || rc=$?
expect "failed git status refuses" 5 "cannot list the changed files"
unstaged "$w/g" && ok "nothing staged after a failed list" || bad "nothing staged after a failed list"
bash "$scripts/install-guards.sh" "$w/g" >/dev/null
git -C "$w/g" add -A
# git puts its own directory first in a hook's PATH: run the hook directly
rc=0; out="$(cd "$w/g" && FAIL_GIT=--cached PATH="$w/shim:$PATH" bash .git/hooks/pre-commit 2>&1)" || rc=$?
expect "failed git diff refuses in the hook" 1 "cannot list the staged files"

[[ -n "${KEEP:-}" ]] || rm -rf "${w:?}"
echo "passed $pass, failed $failn"
[[ $failn -eq 0 ]]
