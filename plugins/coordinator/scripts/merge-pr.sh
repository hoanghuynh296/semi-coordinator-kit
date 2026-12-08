#!/usr/bin/env bash
# The mechanical part of review-merge (steps 1, 6 and 9's bookkeeping) in one call, at most 6
# lines of output. Run it only after the review passed (steps 3 to 5); it checks, merges and
# records, it does not review.
#
# Usage: merge-pr.sh <owner/repo> <N> <head sha> [--session <id>] [--ledger <dir>]
#                    [--method merge|squash|rebase] [--next "<text>"]
#                    [--per-issue "<author session name>"] [--repo-dir <local clone>]
#                    [--owner-approved]
#
#   1. refuses, with one line why and no merge (exit 1), when the PR is not open, its head is not
#      <head sha> (full or a prefix of 7+), or CI on that head is red, pending or has no checks
#      (but see "No CI" below), or its base is a branch the profile's "Owner approves merges into:" line names (none, a
#      <placeholder> or no line: no branch) and --owner-approved is not given; or, after those,
#      when no readable Reviewer pass is recorded for that exact head (#149; written only by
#      hooks/reviewer-verdict.sh; --owner-approved does not replace it). Exempt by content (step
#      1b): a backmerge/* that adds nothing to the release branch, a release/* into it whose every
#      commit is reviewed or a version bump; otherwise they need their own pass too. The release
#      branch is the profile's "Release branch:", else the default branch (#165)
#      No CI (#164): a repo on the profile's "- Repos without PR CI: owner/a, owner/b." line (that
#      exact label at the start of a line outside code fences; plain owner/repo items, case
#      ignored; reading stops at the first item that is not one) merges with no checks when
#      `gh api repos/<repo>/actions/runs?head_sha=<head>` says total_count 0; any run or an
#      unreadable answer refuses. No --ledger or no readable profile lists nothing. Only the owner
#      decides that line. A status-based CI outside GitHub Actions that has not reported yet is
#      not seen. The first output line then says "no CI (profile)"
#   2. `gh pr merge <N> --<method> --delete-branch --match-head-commit <sha>`; the method is
#      --method, else the first word after "Merge method:" in <ledger>/coordination/PROFILE.md
#      (squash or rebase; a <placeholder> is ignored), else merge
#   3. base is not the default branch → closes the PR's linked issues ("Closes #N" fires only on
#      the default branch): closingIssuesReferences (GitHub leaves it empty off the default branch)
#      plus the issues the body names with close[sd] / fix(es|ed) / resolve[sd] (#N or
#      owner/repo#N, optional ":"), each once with the comment "Merged in <owner/repo>#<N>".
#      A keyword counts only at a line start (at most 3 spaces, one optional list marker - * +
#      1.), with the refs joined to it by "," / "and" (#167); not in code, an HTML comment, a
#      block quote or a 4-space line. Any other keyword with a ref, and a ref after a counted one
#      with no joiner, is named, not closed: "; not closed (unsure): <refs>"
#   4. records the PR as pending its Next message in the coordinator's hook state (the
#      merge-reminder hook does not see a `gh pr merge` inside a script), so the Stop guard holds
#      the turn until "PR #<N> merged. Next: ..." is sent. Exempt, as in the hook: heads
#      release/*, backmerge/*, coordinator/*, and PRs by $COORDINATOR_GH_LOGIN
#   5. --per-issue "<name>" (and --next not "(same session)"): prints the session to archive and,
#      with --repo-dir, removes the PR's worktree under <repo>/.claude/worktrees/ with
#      prune-worktrees.sh (kept when dirty or unpushed: its KEEP line is printed)
#
# --session: the coordinator's session id (Claude Code ${CLAUDE_SESSION_ID}, Antigravity the
# Conversation ID; default $COORDINATOR_SESSION_ID). --next: the text after "Next: " (default done).
# --ledger is read only: commit the ledger once at the end of the turn with ledger-commit.sh.
# Output (at most 6 lines):
#   merge-pr: <repo>#<N> merged into <base> (<method>, <sha7>)[; no CI (profile)][; closed <issues>]
#             [; not closed (unsure): <refs>]
#   send to <author>: PR #<N> merged. Next: <text>      (or: no Next message: exempt head <ref>)
#   archive: <name>                                     (--per-issue only)
#   worktree: removed <path> | kept: <reason> | none for <branch>   (--per-issue with --repo-dir)
#   pending Next recorded for <session> | WARNING: ...
# Exit: 0 merged, 1 refused (nothing merged), 2 usage or gh error, 3 the merge failed (the PR is
# not MERGED afterwards), 4 merge state unknown (the pending Next is recorded anyway: check it).
# A nonzero `gh pr merge` on a PR that is MERGED afterwards counts as merged (noted on line 1).
# COORDINATOR_GH: the gh binary (tests). Needs python3. Same output on Claude Code and Antigravity.
set -uo pipefail

# shellcheck source=../hooks/lib.sh
. "$(dirname "$0")/../hooks/lib.sh"
here="$(cd "$(dirname "$0")" && pwd -P)"
gh="${COORDINATOR_GH:-gh}"

usage() { sed -n '6,9p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }
die() { echo "merge-pr: $*"; exit 2; }

repo="${1:-}"; num="${2:-}"; sha="${3:-}"
[[ "$repo" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ && "$num" =~ ^[0-9]+$ && "$sha" =~ ^[0-9a-fA-F]{7,40}$ ]] || usage
shift 3
sid="${COORDINATOR_SESSION_ID:-}"; ledger=""; method=""; next="done"; per_issue=""; repo_dir=""
owner_ok=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --session) [[ $# -ge 2 ]] || usage; sid="$2"; shift 2 ;;
    --ledger) [[ $# -ge 2 ]] || usage; ledger="$2"; shift 2 ;;
    --method) [[ $# -ge 2 && "$2" =~ ^(merge|squash|rebase)$ ]] || usage; method="$2"; shift 2 ;;
    --next) [[ $# -ge 2 && -n "$2" ]] || usage; next="$2"; shift 2 ;;
    --per-issue) [[ $# -ge 2 && -n "$2" ]] || usage; per_issue="$2"; shift 2 ;;
    --repo-dir) [[ $# -ge 2 && -d "$2" ]] || usage; repo_dir="$2"; shift 2 ;;
    --owner-approved) owner_ok=1; shift ;;
    -h|--help) usage ;;
    *) usage ;;
  esac
done
command -v python3 >/dev/null 2>&1 || die "python3 missing"
next="${next//$'\n'/ }"
prof="${ledger:+$ledger/coordination/PROFILE.md}"
[[ -n "$prof" && -f "$prof" ]] || prof=""
# Branches whose merges the owner approves: the words after "Owner approves merges into:",
# split on commas and spaces, each without backticks, quotes, asterisks or a trailing period;
# "none", a <placeholder> or no line means none (the kit default: the coordinator merges).
owner_branches=""
if [[ -n "$prof" ]]; then
  val="$(sed -n 's/.*[Oo]wner approves merges into:[[:space:]]*//p' "$prof" | head -n 1)"
  set -f
  for w in $(printf '%s' "$val" | tr ',' ' '); do
    w="$(printf '%s' "$w" | tr -d '`"*'"'")"; w="${w%.}"; w="${w%;}"
    case "$w" in "") continue ;; "<"*|[Nn]one|"("*) break ;; esac
    owner_branches+=" $w"
  done
  set +f
fi
if [[ -z "$method" ]]; then
  method=merge
  if [[ -n "$prof" ]]; then
    # The first word after "Merge method:", without leading spaces, backticks, quotes or
    # asterisks (`squash`, "squash", **squash**, **Merge method:** squash); a template
    # placeholder (<...>) counts as unset.
    val="$(sed -n 's/.*[Mm]erge [Mm]ethod:[[:space:]]*//p' "$prof" | head -n 1)"
    while [[ "$val" == [[:space:]\`\"\'*]* ]]; do val="${val:1}"; done
    case "$val" in
      "<"*) ;;
      [Ss]quash*) method=squash ;;
      [Rr]ebase*) method=rebase ;;
    esac
  fi
fi

# 1. State, head, CI. The python part prints key=value lines, or "refuse <why>" / "error <why>".
facts="$(python3 -I - "$gh" "$repo" "$num" "$sha" "$prof" "$ledger" <<'PY'
import json, re, subprocess, sys
gh, repo, num, want, prof, ledger = sys.argv[1:7]
want = want.lower()
def run(args):
    p = subprocess.run([gh] + args, capture_output=True, text=True, timeout=60)
    return p.returncode, p.stdout, (p.stderr or p.stdout).strip().splitlines()[-1:] or [""]
def listed_without_ci():  # is repo on the profile line? anything unreadable means no
    try:
        with open(prof, encoding="utf-8-sig") as f:
            text = f.read()
    except (OSError, ValueError):
        return False
    fence = ""
    for line in text.splitlines():
        mark = line.lstrip()[:3]
        if mark in ("\x60\x60\x60", "~~~"):
            fence = mark if not fence else "" if mark == fence else fence
            continue
        m = None if fence else re.match(r"- Repos without PR CI:(.*)", line)
        if not m:
            continue
        value = m.group(1).strip()
        if value.endswith("."):
            value = value[:-1]
        for item in value.split(","):
            item = item.strip()
            if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", item):
                break
            if item.lower() == repo.lower():
                return True
        return False
    return False
rc, out, err = run(["pr", "view", num, "-R", repo, "--json",
                    "state,url,headRefOid,headRefName,baseRefName,author,closingIssuesReferences,body"])
if rc != 0:
    print("error gh pr view: " + err[0]); sys.exit()
try:
    v = json.loads(out)
except ValueError:
    print("error gh pr view: not JSON"); sys.exit()
state = (v.get("state") or "").upper()
head = (v.get("headRefOid") or "").lower()
if state != "OPEN":
    print(f"refuse {repo}#{num} is {state.lower() or 'unknown'}, not open"); sys.exit()
if not head.startswith(want):
    print(f"refuse stale head: {repo}#{num} head is {head[:7]}, reviewed {want[:7]}"); sys.exit()
rc, out, err = run(["pr", "checks", num, "-R", repo, "--json", "name,bucket"])
checks = []
if rc == 0 or out.strip().startswith("["):
    try:
        checks = json.loads(out or "[]")
    except ValueError:
        print("error gh pr checks: not JSON"); sys.exit()
if not checks and rc != 0 and "no checks reported" not in err[0]:
    print("error gh pr checks: " + err[0]); sys.exit()
noci = ""
if not checks:
    why = f"refuse no CI checks on {head[:7]}"
    if not listed_without_ci():
        hint = "" if ledger else "; pass --ledger so the profile is read"
        print(why + ": only a repo on the profile line \"Repos without PR CI:\" merges without them, and the owner decides that line (a DECISIONS.md row)" + hint); sys.exit()
    try:
        rc, out, err = run(["api", f"repos/{repo}/actions/runs?head_sha={head}"])
        runs = json.loads(out).get("total_count") if rc == 0 else None
    except (OSError, ValueError, AttributeError, subprocess.SubprocessError):
        runs = None
    if type(runs) is not int:
        print(why + ": cannot read the workflow runs for this head, so the profile line does not apply"); sys.exit()
    if runs != 0:
        print(why + f", but GitHub has {runs} workflow run(s) for this head: wait for its checks"); sys.exit()
    noci = "1"
red = [c.get("name", "?") for c in checks if c.get("bucket") in ("fail", "cancel")]
pend = [c.get("name", "?") for c in checks if c.get("bucket") == "pending"]
if red:
    print(f"refuse CI red on {head[:7]}: {', '.join(red)}"); sys.exit()
if pend:
    print(f"refuse CI pending on {head[:7]}: {', '.join(pend)} (wait for ci-watch.sh)"); sys.exit()
rc, out, err = run(["repo", "view", repo, "--json", "defaultBranchRef", "--jq", ".defaultBranchRef.name"])
default = out.strip() if rc == 0 else ""
issues = []
for i in v.get("closingIssuesReferences") or []:
    r = i.get("repository") or {}
    owner = (r.get("owner") or {}).get("login")
    name = r.get("name")
    ir = f"{owner}/{name}" if owner and name else repo
    if i.get("number"):
        issues.append(f"{ir}#{i['number']}")
# GitHub fills closingIssuesReferences only for a PR into the default branch, so on any other
# base read the closing keywords from the body too (#167): only a keyword that starts a line
# (at most 3 spaces, one optional list marker) and the refs joined to it by "," / "and".
# HTML comments and code are replaced by a non-space placeholder; other keywords with a ref,
# and a ref after a counted one with no joiner, are "unsure": named, never closed.
body = (v.get("body") or "").replace("\r\n", "\n")
body = re.sub(r"(?s)<!--.*?(?:-->|\Z)|(```|~~~).*?(?:\1|\Z)|`[^`\n]*`", "\x00", body)  # one pass: first opener wins
ref = r"(?:[\w.-]+/[\w.-]+)?#\d+\b"
kw = r"\b(?:close[sd]?|fix(?:es|ed)?|resolve[sd]?)\b:?[ \t]+"
chain = re.compile(r"(?i)" + kw + "(" + ref + r"(?:(?:[ \t]*,[ \t]*(?:and[ \t]+)?|[ \t]+and[ \t]+)(?:" + kw + ")?" + ref + ")*)")
full = lambda r: (r.split("#")[0] or repo) + "#" + r.split("#")[1]
unsure = []
for line in body.split("\n"):
    start = re.match(r" {0,3}(?:(?:[-*+]|\d+\.)[ \t]+)?", line).end()
    for m in chain.finditer(line):
        refs = [full(r) for r in re.findall(ref, m.group(1))]
        if m.start() == start:
            issues += refs
            unsure += [full(r) for r in re.findall(ref, re.match(r"(?:[ \t]+" + ref + ")*", line[m.end():]).group(0))]
        else:
            unsure += refs
issues = list(dict.fromkeys(issues))
unsure = [r for r in dict.fromkeys(unsure) if r not in issues]
u = re.match(r"^https?://[^/]+/([^/]+/[^/]+)/pull/(\d+)", v.get("url") or "")
print("ok")
print("key=" + (u.group(1) + "#" + u.group(2) if u else f"{repo}#{num}"))
print("head=" + head)
print("headref=" + (v.get("headRefName") or ""))
print("base=" + (v.get("baseRefName") or ""))
print("default=" + default)
print("author=" + ((v.get("author") or {}).get("login") or ""))
print("issues=" + " ".join(issues))
print("unsure=" + ", ".join(unsure))
print("noci=" + noci)
PY
)" || die "python3 failed"
first="${facts%%$'\n'*}"
case "$first" in
  ok) ;;
  refuse\ *) echo "merge-pr: refused: ${first#refuse }"; exit 1 ;;
  error\ *) echo "merge-pr: error: ${first#error }"; exit 2 ;;
  *) die "unexpected: $first" ;;
esac
fact() { printf '%s\n' "$facts" | sed -n "s/^$1=//p" | head -n 1; }
head="$(fact head)"; headref="$(fact headref)"; base="$(fact base)"; default="$(fact default)"
author="$(fact author)"; issues="$(fact issues)"; unsure="$(fact unsure)"; key="$(fact key)"
noci=""; [[ "$(fact noci)" == 1 ]] && noci="; no CI (profile)"
if [[ $owner_ok -eq 0 && " $owner_branches " == *" $base "* ]]; then
  echo "merge-pr: refused: merges into $base need the owner's approval (PROFILE.md \"Owner approves merges into:\"); ask once, then rerun with --owner-approved"
  exit 1
fi

# 1b. The Reviewer's pass for this exact head (#149), as the reviewer-verdict hook recorded it in
# $COORD_HOME/verdicts/<owner>__<repo>__<n>__<head>. --owner-approved does not replace it.
# Exempt by content, not by name: backmerge/* into the profile's integration branch when
# compare <R>...<head> is identical or behind; release/* into R when every commit of
# compare <R>...<head> belongs to a merged PR with a pass, or to an exempt backmerge PR, or
# changes only CHANGELOG.md, VERSION or the "version" field of package*.json.
# R, the release branch (#165): the first word after "Release branch:" in the profile; no profile,
# no line, "none" or a <placeholder>: the default branch. One profile serves several repos, so an
# R that is not the default branch and that this repo answers HTTP 404 for is the default too. A
# renamed R answers with another .name (#180): exactly the default branch's name uses the default;
# any other name, no readable name or another lookup error is not exempt. Branch protection is not
# required (the profile is trusted).
# Anything else, or a list that cannot be read or is cut off, needs the head's own pass.
# Read into a variable, not a heredoc inside "$(...)": macOS bash 3.2 scans such a body for quotes.
IFS= read -r -d '' VERDICT_PY <<'PY' || true
import json, os, re, subprocess, sys, urllib.parse
gh, key, head, headref, vdir, prof, base, default = sys.argv[1:9]
repo, num = key.rsplit("#", 1)
low = repo.lower()
def passed(n, sha):  # True, False (no pass), None (unreadable)
    o, r = low.split("/", 1)
    p = os.path.join(vdir, "%s__%s__%s__%s" % (o, r, n, sha.lower()))
    if not os.path.lexists(p):
        return False
    try:
        with open(p, encoding="utf-8") as f:
            lines = [l.rstrip() for l in f.read().split("\n")]
    except (OSError, ValueError):
        return None
    return lines[0] == "Verdict: APPROVE" and "head: " + sha.lower() in [l.lower() for l in lines]
def api(path, *extra):
    try:
        p = subprocess.run([gh, "api", path] + list(extra), capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.SubprocessError) as e:
        raise LookupError(str(e))
    if p.returncode != 0:
        raise LookupError(((p.stderr or p.stdout).strip().splitlines() or ["gh api failed"])[-1])
    try:
        return json.loads(p.stdout)
    except ValueError:
        raise LookupError("not JSON")
def profile_branch(label):  # the first word after "<label>:" in the profile, else ""
    try:
        m = re.search(label + r":\**[ \t]*(.*)", open(prof, encoding="utf-8").read()) if prof else None
    except (OSError, ValueError):
        m = None
    w = re.match(r"[^\s\x60\x22\x27*,;]+", m.group(1).lstrip(" \x60\x22\x27*")) if m else None
    return w.group(0).rstrip(".") if w and not w.group(0).startswith("<") else ""
def integ():
    return profile_branch("[Ii]ntegration branch")
found = []
def release_branch():  # R; LookupError when it cannot be told
    if not found:
        r = profile_branch("[Rr]elease branch")
        if r.lower() in ("", "none"):
            r = default
        if r != default:
            try:
                b = api("repos/%s/branches/%s" % (repo, urllib.parse.quote(r, safe="")))
            except LookupError as e:
                if "HTTP 404" not in str(e):
                    raise
                b = {"name": default}
            n = b.get("name") if isinstance(b, dict) else None
            if not isinstance(n, str) or not n:
                raise LookupError("branch %s: no name in the answer" % r)
            if n != r and n != default:
                raise LookupError("branch %s answers as %s" % (r, n))
            r = n
        found.append(r)
    return found[0]
def compare(sha):
    return api("repos/%s/compare/%s...%s" % (repo, urllib.parse.quote(release_branch()), sha))
behind = {}
def behind_release(sha):
    if sha not in behind:
        behind[sha] = compare(sha).get("status") in ("identical", "behind")
    return behind[sha]
VERSION_LINE = re.compile(r"[+-]\s*\x22version\x22\s*:\s*\x22[^\x22]*\x22\s*,?\s*")
def only_release_files(sha):
    files = api("repos/%s/commits/%s" % (repo, sha)).get("files")
    if not isinstance(files, list):
        return False
    for f in files:
        name = os.path.basename(f.get("filename") or "")
        if name in ("CHANGELOG.md", "VERSION"):
            continue
        if not re.fullmatch(r"package.*\.json", name) or f.get("status") != "modified" or not f.get("patch"):
            return False
        for l in f["patch"].split("\n"):
            if l[:1] in ("+", "-") and l[:3] not in ("+++", "---") and not VERSION_LINE.fullmatch(l):
                return False
    return True
def exempt():  # "" when exempt, else why not
    if not headref.startswith(("backmerge/", "release/")):
        return None
    if not default:
        return "default branch unknown"
    if headref.startswith("backmerge/"):
        b = integ()
        if not b or base != b:
            return "base %s is not the profile's integration branch %s" % (base, b or "(none, --ledger)")
        return "" if behind_release(head) else "it has commits not on %s" % release_branch()
    rb = release_branch()
    if base != rb:
        return "base %s is not the %s branch %s" % (base, "default" if rb == default else "release", rb)
    c = compare(head)
    shas = [x.get("sha") or "" for x in c.get("commits") or []]
    if int(c.get("total_commits") or 0) > len(shas):
        return "the commit list is cut off at %d of %s" % (len(shas), c.get("total_commits"))
    o, r = repo.split("/", 1)
    prs = {}
    for i in range(0, len(shas), 50):
        part = shas[i:i + 50]
        q = "query{repository(owner:%s,name:%s){%s}}" % (json.dumps(o), json.dumps(r), " ".join(
            "c%d:object(oid:%s){... on Commit{associatedPullRequests(first:10){nodes{number state headRefName headRefOid baseRefName}}}}"
            % (j, json.dumps(s)) for j, s in enumerate(part)))
        data = api("graphql", "-f", "query=" + q)["data"]["repository"]
        for j, s in enumerate(part):
            prs[s] = ((data.get("c%d" % j) or {}).get("associatedPullRequests") or {}).get("nodes") or []
    miss = []
    for s in shas:
        ok = False
        for p in prs[s]:
            if p.get("state") != "MERGED":
                continue
            if passed(p.get("number"), p.get("headRefOid") or "") is True:
                ok = True
            elif (p.get("headRefName") or "").startswith("backmerge/") and p.get("baseRefName") == integ() \
                    and behind_release(p.get("headRefOid") or ""):
                ok = True
            if ok:
                break
        if not ok and not only_release_files(s):
            miss.append(s[:7])
    return "" if not miss else "commits without a reviewed PR: " + ", ".join(miss[:5]) + (" ..." if len(miss) > 5 else "")
try:
    why = exempt()
except (LookupError, KeyError, TypeError, AttributeError) as e:
    why = "cannot read its commits: %s" % e
if why == "":
    print("ok"); sys.exit()
v = passed(num, head)
if v is True:
    print("ok"); sys.exit()
if v is None:
    print("refuse cannot read the Reviewer record for %s at %s" % (key, head[:7])); sys.exit()
note = " (%s not exempt: %s)" % (headref, why) if why else ""
try:
    t, k, h, r = open(os.path.join(vdir, ".last-skip"), encoding="utf-8").readline().strip().split(" ", 3)
    if k.lower() == key.lower() and h == head.lower():
        note += "; the Reviewer's last output was skipped: " + r
except (OSError, ValueError):
    pass
print("refuse no Reviewer pass recorded for %s at %s%s: run coordinator:reviewer on this head (or the owner merges in the GitHub UI)" % (key, head[:7], note))
PY
verdict="$(python3 -I -c "$VERDICT_PY" "$gh" "$key" "$head" "$headref" "$COORD_HOME/verdicts" "$prof" "$base" "$default")" || die "python3 failed"
case "$verdict" in
  ok) ;;
  refuse\ *) echo "merge-pr: refused: ${verdict#refuse }"; exit 1 ;;
  *) die "unexpected: $verdict" ;;
esac

# Record the PR as pending its Next (registered coordinator only) and print the line to send.
reg_ok=0; [[ -n "$sid" ]] && registration_file "$sid" >/dev/null && reg_ok=1
record_next() {
  if [[ -z "$sid" ]]; then
    state_line="WARNING: no --session: pending Next not recorded, the Stop guard will not hold the turn"
  elif [[ $reg_ok -eq 0 ]]; then
    state_line="WARNING: $sid is not a registered coordinator: pending Next not recorded"
  elif pending_add "$sid" "$key"; then
    state_line="pending Next recorded for $sid; the Stop guard holds the turn until it is sent"
  else
    state_line="WARNING: could not record the pending Next for $sid"
  fi
  ref="#$num"
  if [[ $reg_ok -eq 1 && "$(pending_keys "$sid" "$num" | grep -c . || true)" -gt 1 ]]; then ref="$key"; fi
  echo "send to ${per_issue:-the author}: PR $ref merged. Next: $next"
}

# 2. Merge. gh may exit nonzero although the merge landed (branch delete failed, timeout), so the
# PR's state decides, never the exit code.
merge_rc=0
out="$("$gh" pr merge "$num" -R "$repo" "--$method" --delete-branch --match-head-commit "$head" 2>&1)" || merge_rc=$?
merge_err="$(printf '%s\n' "$out" | grep . | tail -1)"
state="$("$gh" pr view "$num" -R "$repo" --json state --jq .state 2>/dev/null)" || state=""
if [[ -z "$state" ]]; then
  echo "merge-pr: $repo#$num merge state unknown$noci (gh pr merge exit $merge_rc${merge_err:+: $merge_err}): check it and send the Next anyway"
  if next_exempt "$headref" "$author"; then echo "no Next message: exempt head $headref"; exit 4; fi
  record_next; echo "$state_line"; exit 4
fi
if [[ "$state" != "MERGED" ]]; then
  echo "merge-pr: merge failed: $repo#$num is $state${merge_err:+: $merge_err}"
  exit 3
fi
result="merge-pr: $repo#$num merged into $base ($method, ${head:0:7})$noci"
[[ $merge_rc -ne 0 ]] && result+="; gh pr merge exited $merge_rc (${merge_err:-no message}; check the branch was deleted)"

# 3. Linked issues when the base is not the default branch.
if [[ -n "$issues" && -n "$default" && "$base" != "$default" ]]; then
  closed=""; failed=""
  for i in $issues; do
    if "$gh" issue close "${i##*#}" -R "${i%#*}" --comment "Merged in $repo#$num" >/dev/null 2>&1; then
      closed+="${closed:+, }$i"
    else
      failed+="${failed:+, }$i"
    fi
  done
  [[ -n "$closed" ]] && result+="; closed $closed"
  [[ -n "$failed" ]] && result+="; could not close $failed"
elif [[ -n "$issues" && -z "$default" ]]; then
  result+="; default branch unknown: check $issues"
fi
[[ -n "$unsure" && -n "$default" && "$base" != "$default" ]] && result+="; not closed (unsure): $unsure"
echo "$result"

# 4. Next: exempt heads, else record it pending for the Stop guard.
if next_exempt "$headref" "$author"; then
  echo "no Next message: exempt head $headref"
  exit 0
fi
record_next

# 5. A per-issue author: archive it and check its worktree (not when it goes on, same session).
if [[ -n "$per_issue" && "$next" != *"(same session)"* ]]; then
  echo "archive: $per_issue"
  if [[ -n "$repo_dir" ]]; then
    wt="$(git -C "$repo_dir" worktree list --porcelain 2>/dev/null | awk -v b="refs/heads/$headref" '
      /^worktree / {p=substr($0, 10)} $0 == "branch " b && p ~ /\/\.claude\/worktrees\// {print p; exit}')"
    if [[ -z "$wt" ]]; then
      echo "worktree: none for $headref"
    else
      pr_out="$(bash "$here/prune-worktrees.sh" "$wt" --no-session-check --min-age-hours 0 --apply 2>&1)"
      line="$(printf '%s\n' "$pr_out" | grep -E '^(REMOVE|KEEP|STRAY)' | head -1)"
      case "$line" in
        REMOVE*) echo "worktree: removed $wt" ;;
        KEEP*) echo "worktree: kept: ${line#KEEP } (tell the agent's issue)" ;;
        *) echo "worktree: check $wt: $(printf '%s\n' "$pr_out" | grep . | tail -1)" ;;
      esac
    fi
  fi
fi
echo "$state_line"
exit 0
