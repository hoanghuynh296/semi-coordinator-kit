#!/usr/bin/env bash
# The mechanical checks of the audit (procedures/audit.md) in one call; prints only findings.
# Usage: audit-check.sh <ledger-dir> <unit checkout>... [--sessions <file>] [--limit N] [--apply]
#                       [--discard <glob>]... [--prune-root <dir>]...
#        audit-check.sh --list        every check: its id and what it looks at
#
#   --sessions    the JSON of list_sessions (include_archived false), for the session and worktree
#                 checks; --limit is the limit it was listed with (default 200)
#   --apply       let prune-worktrees.sh remove finished worktrees (default: only count them)
#   --discard     passed to prune-worktrees.sh
#   --prune-root  prune under these folders instead of the unit checkouts (a group's root)
#
# Output: "<id>: <finding and what to do>", "unchecked <id>: <why>" for what could not be
# looked at, then "audit-check: <n> finding(s), <m> unchecked". Writes nothing but what
# stall-check.sh records, `git fetch` in the units and, with --apply, the worktree removal.
# Exit 0, findings or not; 2 bad arguments or no python3. COORDINATOR_GH: the gh binary (tests).
set -uo pipefail
command -v python3 >/dev/null 2>&1 || { echo "audit-check: python3 missing" >&2; exit 2; }
here="$(cd "$(dirname "$0")" && pwd -P)"

exec python3 -I - "$here" "$BASH" "$@" <<'PY'
import datetime, json, os, re, signal, subprocess, sys

here, bash, argv = sys.argv[1], sys.argv[2], sys.argv[3:]
KIT_REPO = "hoanghuynh296/semi-coordinator-kit"
LOCK = ".claude/lean-tools.lock.json"
MAX_PRS, MAX_DAYS = 15, 14  # the ceiling of a unit whose PROFILE.md "Release" cell names none
TIMEOUT = int(os.environ.get("COORDINATOR_AUDIT_TIMEOUT") or 600)  # seconds per script (tests)
CHECKS = [  # id, what it looks at; the order of the output
    ("hook", "the ledger's lint pre-commit hook is installed and current"),
    ("lint", "ledger-lint.sh errors and warnings"),
    ("drift", "open PRs, open issues and commits ahead against the ledger and ROADMAP.md"),
    ("groups", "open issues outside every release group; complete, unreleased groups"),
    ("ceiling", "units past their ceiling: PRs or days ahead, from the PROFILE.md Release cell"),
    ("idle", "a unit with waiting work and nothing in progress"),
    ("backlog", "fewer than two next issues for a unit"),
    ("debt", "verification debt rows with empty fields or no issue"),
    ("agents", "agents-lint.sh warnings on the units' instruction files"),
    ("profile", "the 'Owner approves merges into:' line"),
    ("sessions", "merged PR sessions, '(old)' sessions, split archive lines"),
    ("pending", "lines under Pending starts"),
    ("worktrees", "finished, unsaved and stray worktrees (prune-worktrees.sh)"),
    ("kit", "installed kit against the newest release and the Kit: line"),
    ("lean", "lean tools lock and Tools line per unit"),
    ("reportto", "the agent report guard per unit"),
    ("stalls", "stall-check.sh ASK and OWNER"),
    ("giveups", "give-ups.sh since the last audit"),
]

def usage(msg):
    sys.stderr.write("audit-check: %s\nusage: audit-check.sh <ledger-dir> <unit checkout>... "
                     "[--sessions <file>] [--limit N] [--apply] [--discard <glob>] [--prune-root <dir>]\n" % msg)
    sys.exit(2)

pos, sessions_file, limit, apply, discards, prune_roots = [], None, 200, False, [], []
while argv:
    a = argv.pop(0)
    if a == "--list":
        for i, d in CHECKS:
            print("%s\t%s" % (i, d))
        sys.exit(0)
    elif a == "--apply":
        apply = True
    elif a in ("--sessions", "--limit", "--discard", "--prune-root"):
        if not argv:
            usage(a + " needs a value")
        v = argv.pop(0)
        if a == "--sessions":
            sessions_file = v
        elif a == "--discard":
            discards.append(v)
        elif a == "--prune-root":
            prune_roots.append(v)
        elif v.isdigit():
            limit = int(v)
        else:
            usage("--limit needs a number")
    elif a.startswith("-"):
        usage("unknown option " + a)
    else:
        pos.append(a)
if len(pos) < 2:
    usage("give the ledger folder and at least one unit checkout")
ledger = pos[0]
if not os.path.isfile(os.path.join(ledger, "COORDINATION.md")):
    usage("no COORDINATION.md in " + ledger)

findings, unchecked, current = [], [], [""]
def find(text):
    findings.append("%s: %s" % (current[0], text))
def skip(text):
    unchecked.append("unchecked %s: %s" % (current[0], text))

def run(args, timeout=60):  # (exit code, stdout, last error line)
    try:
        p = subprocess.Popen(args, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
                             errors="replace", start_new_session=True)
    except OSError as e:
        return 127, "", str(e)
    try:
        out, errs = p.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(p.pid, signal.SIGKILL)  # its children too: they hold the pipes
        except OSError:
            pass
        p.communicate()
        return 124, "", "no answer in %ss" % timeout
    err = (errs or out).strip().splitlines()
    return p.returncode, out, err[-1] if err else "exit %d" % p.returncode
def git(d, *args):
    rc, out, _ = run(["git", "-C", d] + list(args))
    return out.strip() if rc == 0 else None
def gh(*args):  # parsed JSON; raises LookupError
    rc, out, err = run([os.environ.get("COORDINATOR_GH") or "gh"] + list(args))
    if rc != 0:
        raise LookupError(err)
    try:
        return json.loads(out)
    except ValueError:
        raise LookupError("gh answered no JSON")
def script(name, *args, timeout=TIMEOUT):
    return run([bash, os.path.join(here, name)] + list(args), timeout=timeout)

def read(*parts):
    try:
        with open(os.path.join(*parts), encoding="utf-8", errors="replace") as fh:
            text = fh.read()
    except OSError:
        return ""
    return re.sub(r"<!--.*?-->", lambda m: "\n" * m.group(0).count("\n"), text, flags=re.S)

coordination = read(ledger, "COORDINATION.md")
roadmap = read(ledger, "coordination", "ROADMAP.md")
profile = read(ledger, "coordination", "PROFILE.md")

def tables(text):  # (header cells in lower case, row cells) of every table
    head = None
    for line in text.splitlines():
        if not line.lstrip().startswith("|"):
            head = None
            continue
        cells = [c.strip() for c in re.split(r"(?<!\\)\|", line.strip().strip("|"))]
        if head is None:
            head = [c.lower() for c in cells]
        elif set("".join(cells)) - set("-: "):
            yield head, cells

def section(text, title):  # the lines under "## <title>"
    out, on = [], False
    for line in text.splitlines():
        if re.match(r"#{1,2}\s", line):
            on = bool(re.match(r"##\s+" + title, line, re.I))
        elif on:
            out.append(line)
    return out

# ---- units -------------------------------------------------------------------------------
repos = []
for unit in pos[1:]:
    top = git(unit, "rev-parse", "--show-toplevel") if os.path.isdir(unit) else None
    if not top:
        usage("not a git checkout: " + unit)
    url = git(top, "config", "--get", "remote.origin.url") or ""
    m = re.search(r"github\.com[:/]([^/]+)/([^/]+?)(?:\.git)?/?$", url)
    slug = "%s/%s" % m.groups() if m else ""
    name = os.path.basename(top)
    names = {name.lower()}
    if slug:
        names |= {slug.lower(), slug.split("/")[1].lower()}
    repos.append({"top": os.path.realpath(top), "name": name, "slug": slug, "names": names,
                  "issues": None, "prs": None})
all_names = set().union(*(r["names"] for r in repos))

def refs(text):  # [(repo prefix or "", number)]
    return [(p.lower().strip("/"), int(n)) for p, n in re.findall(r"([A-Za-z0-9_.\-/]*)#(\d+)\b", text)]
def of_repo(prefix, repo):  # a bare number, or an alias no unit answers to, may be any unit's
    return not prefix or prefix in repo["names"] or (prefix not in all_names and "/" not in prefix)

# ---- the ledger's unit rows --------------------------------------------------------------
paths = {}  # unit name -> the values of its PROFILE "Repo / path" cell
tools, release, modes = {}, {}, {}
for head, cells in tables(profile):
    if head[0] != "unit":
        continue
    row = dict(zip(head, cells))
    for k, v in row.items():
        if k.startswith("repo"):
            paths[cells[0].lower()] = [x.strip() for x in (re.findall(r"`([^`]+)`", v) or v.split(","))]
    for k, v in row.items():
        if re.match(r"release(?!d)", k):  # "Release", not "Released by"
            release[cells[0].lower()] = v
    if "session" in row:
        modes[cells[0].lower()] = row["session"].lower()
    if "tools" in row:
        tools[cells[0].lower()] = row["tools"]

def mapped(unit):
    out = []
    for r in repos:
        hit = unit in r["names"]
        for v in paths.get(unit, []):
            v = v.rstrip("*").rstrip("/")
            if not v:
                continue
            if v.lower() in r["names"]:
                hit = True
            elif os.path.realpath(os.path.join(ledger, v)) == r["top"]:
                hit = True
        hit and out.append(r)
    if not out and len(repos) == 1 and any("**" in v for v in paths.get(unit, [])):
        out = list(repos)  # a lane inside the one repo
    return out

def open_refs(cell):  # the issues an "In progress" cell still holds
    run_ = r"(?:[A-Za-z0-9_.\-/]*#\d+(?:\s*(?:,|&|\band\b)?\s*)?)+"
    cell = re.sub(r"(?i)\bPR\s*#\d+", "", cell)
    cell = re.sub(r"(?i)" + run_ + r"\(?\s*(?:merged|done|closed)\b", "", cell)
    cell = re.sub(r"(?i)\b(?:then|next|later|after)\b\s*:?\s*" + run_, "", cell)
    return refs(cell)

units = []
for head, cells in tables(coordination):
    if head[0] != "unit" or "in progress" not in head:
        continue
    row = dict(zip(head, cells))
    name = cells[0].strip("`* ")
    if name.startswith("<"):
        continue
    ahead = next((v for k, v in row.items() if "ahead" in k), "")
    m = re.match(r"\s*\**(\d+)\b", ahead)
    n = int(m.group(1)) if m else 0 if re.match(r"(?i)\s*(nothing|none|no|[-–—])?\s*($|[;,(])", ahead) else None
    since = re.search(r"since\s+(\d{4}-\d{2}-\d{2})", ahead)
    units.append({"name": name, "repos": mapped(name.lower()), "busy": open_refs(row.get("in progress", "")),
                  "ahead": n, "since": since.group(1) if since else ""})

def busy(repo):
    return {n for u in units if repo in u["repos"] for p, n in u["busy"] if of_repo(p, repo)}

# ---- ROADMAP.md ----------------------------------------------------------------------------
items, groups, unit_text = [], [], {}
def parse_roadmap():
    fence, unit, group = False, None, None
    for i, line in enumerate(roadmap.splitlines(), 1):
        if re.match(r"\s*(```|~~~)", line):
            fence = not fence
            continue
        if fence or line.startswith("    "):
            continue
        h = re.match(r" {0,3}(#{1,4})\s+(.*)", line)
        if h:
            level, title = len(h.group(1)), h.group(2).strip()
            group = None
            if level <= 2:
                unit = None
            elif level == 3:
                unit = title.strip("`* ").lower()
                unit_text.setdefault(unit, "")
            elif re.match(r"Group\s", title) and "<" not in title:
                group = {"title": title, "items": []}
                groups.append(group)
            continue
        if unit:
            unit_text[unit] += line + "\n"
        m = re.match(r"\d+\.\s+(.*)", line)
        if not m:
            continue
        text = re.sub(r"^(?:DONE\s+|\(blocked on:[^()]*\)\s*)+", "", m.group(1))
        ref = re.match(r"([A-Za-z0-9_.\-/]*)#(\d+)\b", text)
        if not ref:
            continue
        item = {"line": i, "done": m.group(1).startswith("DONE "), "blocked": "(blocked on:" in m.group(1),
                "prefix": ref.group(1).lower(), "n": int(ref.group(2)), "unit": unit}
        items.append(item)
        group is not None and group["items"].append(item)
parse_roadmap()

def item_repos(it):
    return [r for r in repos if of_repo(it["prefix"], r)]
def closed(it):  # True only when every repo it may mean was read and none has it open
    rs = item_repos(it)
    return bool(rs) and all(r["issues"] is not None and it["n"] not in r["issues"] for r in rs)

# ---- checks ----------------------------------------------------------------------------------
def check_hook():
    rel = git(ledger, "rev-parse", "--git-path", "hooks/pre-commit")
    hook = os.path.join(ledger, rel) if rel else ""
    copy = os.path.join(os.path.dirname(hook), "coordinator-ledger-lint.sh")
    fix = 'run install-guards.sh "%s"' % ledger
    if "coordinator-kit ledger-lint pre-commit" not in read(hook):
        find("the ledger repo has no ledger-lint pre-commit hook: " + fix)
    else:
        try:
            same = open(copy, "rb").read() == open(os.path.join(here, "ledger-lint.sh"), "rb").read()
        except OSError:
            same = False
        if not same:
            find("the hook holds an older lint: " + fix)

def check_lint():
    rc, out, err = script("ledger-lint.sh", ledger)
    if rc not in (0, 1) or "ledger-lint: " not in out:
        return skip(err)
    for line in out.splitlines():
        m = re.match(r"warning: COORDINATION\.md:(\d+): unit ahead of its release since", line)
        if m:
            row = coordination.splitlines()[int(m.group(1)) - 1].strip().strip("|")
            if row.split("|")[0].strip("`* ") in {u["name"] for u in units if u["since"]}:
                continue  # the ceiling check reads this row, with the unit's own ceiling
        if line.startswith(("error:", "warning:")):
            find(line)

def fetch_github():
    for r in repos:
        if not r["slug"]:
            skip("%s: origin is not a GitHub repo" % r["name"])
            continue
        for key, cmd, cap, extra in (("issues", "issue", 500, "number,title,labels"),
                                     ("prs", "pr", 200, "number,headRefName")):
            try:
                got = gh(cmd, "list", "-R", r["slug"], "--state", "open", "--limit", str(cap), "--json", extra)
            except LookupError as e:
                skip("%s: open %ss: %s" % (r["slug"], cmd, e))
                continue
            if len(got) >= cap:
                skip("%s: more than %d open %ss" % (r["slug"], cap, cmd))
                continue
            r[key] = {x["number"]: x for x in got}

def check_drift():
    fetch_github()
    for u in units:
        if not u["repos"]:
            skip("ledger unit %s: no checkout for it among the arguments" % u["name"])
            continue
        for p, n in u["busy"]:
            rs = [r for r in u["repos"] if of_repo(p, r)]
            if rs and all(r["issues"] is not None and n not in r["issues"] for r in rs):
                find("%s: In progress names #%d, which is not an open issue (GitHub is right: fix the ledger)"
                     % (u["name"], n))
    ledger_refs = refs(coordination)
    for r in repos:
        for n, pr in sorted((r["prs"] or {}).items()):
            branch = pr.get("headRefName", "")
            lead = re.match(r"\D*?(\d+)(?:-|$)", branch.rsplit("/", 1)[-1])
            if any(x == n and of_repo(p, r) for p, x in ledger_refs) or (lead and int(lead.group(1)) in busy(r)):
                continue
            find("%s: open PR #%d (%s) is not in COORDINATION.md" % (r["slug"], n, branch))
    for it in items:
        if not it["done"] and closed(it):
            find("ROADMAP.md:%d: #%d is closed and not marked DONE" % (it["line"], it["n"]))
    ahead()

def profile_branch(label):
    m = re.search(label + r":\**[ \t]*(.*)", profile)
    w = re.match(r"[^\s`\"'*,;]+", m.group(1).lstrip(" `\"'*")) if m else None
    b = w.group(0).rstrip(".") if w else ""
    return "" if b.startswith("<") or b.lower() == "none" else b

def ahead():
    integ, rel = profile_branch("[Ii]ntegration branch"), profile_branch("[Rr]elease branch")
    if re.search(r"(?i)integration and release branch:|integration branch:\**[ \t`]*none\b", profile):
        return  # one branch: nothing to be ahead of
    if not integ or not rel:
        return skip("commits ahead: PROFILE.md names no integration and release branch")
    if integ == rel:
        return
    for r in repos:
        rows = [u for u in units if r in u["repos"]]
        if not r["slug"] or not rows:
            continue
        try:
            c = gh("api", "repos/%s/compare/%s...%s" % (r["slug"], rel, integ))
            total, commits = c["ahead_by"], c.get("commits", [])
        except (LookupError, KeyError, TypeError) as e:
            skip("%s: %s...%s: %s" % (r["slug"], rel, integ, e))
            continue
        prs, other = set(), 0
        for x in commits:
            first = x["commit"]["message"].split("\n", 1)[0]
            if re.search(r"(?i)from \S+/(backmerge|release)/", first) \
                    or re.match(r"Merge (remote-tracking )?branch '(origin/)?%s'" % re.escape(rel), first):
                continue
            m = re.match(r"Merge pull request #(\d+)", first) or re.search(r"\(#(\d+)\)$", first)
            if m:
                prs.add(m.group(1))
            else:
                other += 1
        said = None if any(u["ahead"] is None or len(u["repos"]) > 1 for u in rows) else sum(u["ahead"] for u in rows)
        rebase = re.search(r"(?i)merge method:\**[ \t`]*rebase", profile)
        if (other and not prs) or (rebase and total):
            skip("%s: %d commits ahead carry no PR number to count (rebase merge?): compare with the "
                 "ledger (%s PRs) by hand" % (r["slug"], total, "?" if said is None else said))
            continue
        if len(commits) < total:
            skip("%s: %d commits ahead, too many to count PRs: compare by hand" % (r["slug"], total))
            continue
        r["prs_ahead"] = len(prs)
        if said is None:
            skip("%s: %d PRs (%d commits) ahead: compare with the ledger by hand" % (r["slug"], len(prs), total))
            continue
        if said != len(prs):
            find("%s: the ledger says %d PRs ahead, GitHub %d (%d commits): fix the ledger"
                 % (r["slug"], said, len(prs), total))

def check_groups():
    listed = [it for g in groups for it in g["items"]] if groups else items
    for r in repos:
        if r["issues"] is None:
            skip("%s: open issues not read" % r["name"])
            continue
        have = {it["n"] for it in listed if of_repo(it["prefix"], r)}
        out = sorted(set(r["issues"]) - have)
        if out:
            find("%s: open issues in no release group of ROADMAP.md: %s"
                 % (r["slug"], " ".join("#%d" % n for n in out)))
    for g in groups:
        if g["items"] and all(it["done"] or closed(it) for it in g["items"]):
            find("'%s' has every issue closed and is not released: releasing it is the next item" % g["title"])

def lint_days():  # CEILING_DAYS as ledger-lint.sh reads it: .ledger-lint, then the environment
    set_ = re.findall(r"(?m)^\s*CEILING_DAYS\s*=\s*(\d+)\s*$", read(ledger, ".ledger-lint"))
    env = os.environ.get("CEILING_DAYS", "")
    return int(env) if env.isdigit() else int(set_[-1]) if set_ else MAX_DAYS

# (PRs, days): "ceiling 2 weeks or 15 PRs" in the unit's Release cell; days that only repeat the
# kit default give way to the project's CEILING_DAYS
def ceiling(unit):
    cell = release.get(unit, "")
    cell = cell[max(cell.lower().find("ceiling"), 0):]
    prs = re.search(r"(\d+)\s*PRs?\b", cell)
    span = re.search(r"(\d+)\s*(week|day)s?\b", cell)
    days = int(span.group(1)) * (7 if span.group(2) == "week" else 1) if span else MAX_DAYS
    if days == MAX_DAYS:
        days = lint_days()
    return int(prs.group(1)) if prs else MAX_PRS, days

def check_ceiling():
    for u in units:
        n = max([u["ahead"] or 0] + [r.get("prs_ahead", 0) for r in u["repos"]])
        max_prs, max_days = ceiling(u["name"].lower())
        try:
            none_ahead = u["ahead"] == 0 and not n  # said to be 0, and GitHub counts none either
            age = 0 if none_ahead else (datetime.date.today() - datetime.date.fromisoformat(u["since"])).days
        except ValueError:
            age = 0
        over = ["%d PRs ahead (ceiling %d)" % (n, max_prs)] if n > max_prs else []
        if age > max_days:
            over.append("ahead for %d days (ceiling %d)" % (age, max_days))
        if over:
            find("%s: %s: no new feature issue; split the group and release what is verified, or finish it"
                 % (u["name"], ", ".join(over)))

def waiting(u):  # (the issues next for a unit, not in progress; blocked ones; its list says none)
    key = u["name"].lower()
    taken = {n for _, n in u["busy"]}
    own = [it for it in items if it["unit"] == key]
    if own:
        nxt = [(it["n"], it["blocked"]) for it in own if not it["done"] and not closed(it)]
    else:
        nxt = [(n, False) for r in u["repos"] for n in sorted(r["issues"] or {})
               if any(l.get("name") == "task" for l in r["issues"][n].get("labels", []))]
    return [x for x in nxt if x[0] not in taken], "nothing planned" in unit_text.get(key, "").lower()

def check_idle():
    for u in units:
        live = [n for p, n in u["busy"] for r in u["repos"]
                if of_repo(p, r) and (r["issues"] is None or n in r["issues"])]
        if live or not u["repos"]:
            continue
        free = [n for n, blocked in waiting(u)[0] if not blocked]
        if free:
            find("%s: nothing in progress, %d waiting, next #%d: hand it out in the next batched message, "
                 "or say why not (an owner pause)" % (u["name"], len(free), free[0]))

def check_backlog():
    for u in units:
        if not u["repos"]:
            continue
        nxt, none = waiting(u)
        if len(nxt) < 2 and not none:
            find("%s: %d next issue(s), want 2: create them (ticket.md), or write \"nothing planned\" in "
                 "its list" % (u["name"], len(nxt)))

def check_debt():
    level, head, noted = 0, None, False
    for i, line in enumerate(roadmap.splitlines(), 1):
        h = re.match(r"\s*(#{1,6})\s+(.*)", line)
        if h:
            if re.match(r"(?i)verification debt\b", h.group(2)):
                level = len(h.group(1))
            elif len(h.group(1)) <= level:
                level = 0
            continue
        if not level or not line.lstrip().startswith("|"):
            head = None
            continue
        cells = [c.strip() for c in re.split(r"(?<!\\)\|", line.strip().strip("|"))]
        if head is None:
            head = [c.lower() for c in cells]
            continue
        if not set("".join(cells)) - set("-: ") or re.match(r"<[^>]*>$", cells[0]) or not any(cells):
            continue
        row = dict(zip(head, cells))
        need = ("unit", "since", "waits on")
        if any(k not in head for k in need):
            noted or find("ROADMAP.md:%d: a debt table without Unit, Since, Waits on columns: add them" % i)
            noted = True
            continue
        empty = [k for k in need if row.get(k, "") in ("", "-", "–", "—", "?")]
        if empty:
            find("ROADMAP.md:%d: debt row without %s: fill it (Since = the merge date)" % (i, ", ".join(empty)))
        if re.match(r"(?i)(an?\s+|any\s+)?agents?\b(?!-)", row["waits on"]) and not re.search(r"#\d+", line):
            find("ROADMAP.md:%d: debt waits on an agent with no issue: put one in the open group, first in "
                 "the unit's backlog, and name it in the row" % i)

def check_agents():
    rc, out, err = script("agents-lint.sh", "--ledger", ledger, *[r["top"] for r in repos])
    if rc != 0 or "agents-lint: " not in out:
        return skip(err)
    unit = ""
    for line in out.splitlines():
        if line.startswith("== "):
            unit = line[3:] + ": "
        elif line.startswith("warn: "):
            find("%s%s (an issue in that unit)" % (unit, line[6:]))

def check_profile():
    if "Owner approves merges into:" not in profile:
        find("PROFILE.md lacks 'Owner approves merges into:': add it with none, and a DECISIONS.md row")

def under_project(path):
    roots = [r["top"] for r in repos] + [os.path.realpath(ledger)] + [os.path.realpath(p) for p in prune_roots]
    p = os.path.realpath(path) if path else ""
    return any(p == d or p.startswith(d + os.sep) for d in roots)

sessions = {"rows": None, "full": False}
def load_sessions():
    if not sessions_file:
        return "no --sessions <list_sessions JSON file>"
    try:
        with open(sessions_file, encoding="utf-8") as fh:
            data = json.load(fh)
        rows = data if isinstance(data, list) else data["sessions"]
        assert all(isinstance(s, dict) for s in rows)
    except (OSError, ValueError, KeyError, TypeError, AssertionError):
        return "the sessions file is not list_sessions JSON"
    sessions["rows"], sessions["full"] = rows, len(rows) >= limit
    return ""

def session_modes(title, cwd):  # "standing" / "per-issue" of the units a session may be
    names = set(modes) | {u["name"].lower() for u in units}
    m = re.match(r"Agent:\s*(.+?)(\s+#\d+.*)?$", title)
    if m and m.group(1).lower() in names:
        hit = [m.group(1).lower()]
    else:  # by cwd: the unit whose repo, or lane in it, holds it most closely
        p, depth = os.path.realpath(cwd), {}
        for k in names:
            lanes = [os.path.join(r["top"], v.rstrip("*").rstrip("/"))
                     for r in mapped(k) for v in paths.get(k, []) if "**" in v]
            for d in lanes + [r["top"] for r in mapped(k)]:
                if p == d or p.startswith(d + os.sep):
                    depth[k] = max(depth.get(k, 0), len(d))
        hit = [k for k in depth if depth[k] == max(depth.values())]
    out = {"standing" if "standing" in modes.get(k, "") and not re.search(r"per[- ]issue", modes[k])
           else "per-issue" for k in hit}
    if not out and m and not m.group(2):
        out = {"standing"}  # "Agent: <name>" without an issue is the standing name
    return out

def check_sessions():
    queue = [l for l in section(coordination, "Owner queue") if re.search(r"(?i)\barchive\b.*\bsessions?\b", l)]
    if len(queue) > 1:
        find('%d archive lines in the owner queue: merge into one "Archive finished sessions: <names>"' % len(queue))
    why = load_sessions()
    if why:
        return skip(why)
    if sessions["full"]:
        skip("the list has %d rows and may be cut off: list again with a higher limit and pass it as "
             "--limit <n>" % len(sessions["rows"]))
    for s in sessions["rows"]:
        title = s.get("title") or s.get("name") or "?"
        if s.get("isArchived") or not under_project(s.get("cwd")):
            continue
        state = (s.get("prState") or (s.get("pr") or {}).get("state") or "").upper()
        if "(old)" in title:
            if s.get("isRunning") or s.get("state") == "working":
                find("'%s' is working: renamed by mistake, rename it back or stop it" % title)
        elif state == "MERGED" and not title.startswith("Coordinator:"):
            kinds = session_modes(title, s.get("cwd"))
            if kinds == {"standing"}:
                continue  # archived only when it is replaced
            note = " (PR linked by Claude: check it is the session's own)" if s.get("prLinkedByClaude") else ""
            todo = "a per-issue agent is archived now" if kinds == {"per-issue"} \
                else "if it is a per-issue agent, archive it (a standing one only when replaced)"
            find("'%s': its PR merged%s; %s (archive_session, sessions.md)" % (title, note, todo))

def check_pending():
    for line in section(coordination, "Pending starts"):
        m = re.match(r"\s*[-*]\s+(.*)", line)
        if m and not re.match(r"(?i)none\b", m.group(1)):
            find("%s: older than the latest owner turn -> tell the owner, start it this turn if "
                 "owner-started (caps: sessions.md)" % m.group(1))

def check_worktrees():
    if sessions["rows"] is None:
        why = load_sessions()
        if why:
            return skip(why)
    act = apply and not sessions["full"]
    args = [r["top"] for r in repos] if not prune_roots else prune_roots
    args = args + ["--sessions", sessions_file, "--apply" if act else "--dry-run"]
    for d in discards:
        args += ["--discard", d]
    rc, out, err = script("prune-worktrees.sh", *args, timeout=None if act else TIMEOUT)
    if rc not in (0, 1) or not re.search(r"(?m)^Summary", out):
        skip("prune-worktrees.sh did not finish (%s): run it by hand" % err)
    for line in out.splitlines():
        if line.startswith("STRAY "):
            find(line + ": tell the owner")
        elif line.startswith("FAILED "):
            find(line)
        elif line.startswith("KEEP ") and re.search(r": (uncommitted changes|HEAD \S+ is not)", line):
            find(line + ": a finished session's unsaved work goes to its unit (issue or message)")
        elif line.startswith("Summary") and not re.search(r"\b0 (removed|to remove)\b", line):
            find(line if act else line + " (not removed: no --apply, or a cut-off session list: list again, --limit <n>)")

def version(text):
    m = re.search(r"(\d+)\.(\d+)\.(\d+)", text or "")
    return tuple(map(int, m.groups())) if m else None
def dotted(v):
    return ".".join(map(str, v))

def check_kit():
    have = None
    for manifest in (("..", ".claude-plugin", "plugin.json"), ("..", "plugin.json")):
        m = re.search(r'"version"\s*:\s*"([^"]+)"', read(here, *manifest))
        have = have or (version(m.group(1)) if m else None)
    if not have:
        return skip("no version in the plugin manifest")
    try:
        new = version(gh("release", "view", "--repo", KIT_REPO, "--json", "tagName")["tagName"])
        if new and new > have:
            find("installed %s, newest release %s: tell the kit's coordinator" % (dotted(have), dotted(new)))
    except (LookupError, KeyError, TypeError) as e:
        skip("newest release: %s" % e)
    m = re.search(r"^Kit:\s*v?(\d+\.\d+\.\d+)", coordination, re.M)
    done = version(m.group(1)) if m else None
    if not done:
        find("no 'Kit:' line in COORDINATION.md: assume the oldest kit you can prove (else 0.10.0), then as below")
    if not done or done < have:
        find("Kit: %s, this kit is %s: do every Upgrade item of the kit's CHANGELOG.md for the releases "
             "after it (below 0.14.0: \"Upgrade to 0.14.0\"), owner-only ones to the owner queue, set Kit:, "
             "report the steps done and left" % (dotted(done) if done else "missing", dotted(have)))

def check_lean():
    integ = profile_branch("[Ii]ntegration branch")
    for r in repos:
        top = r["top"]
        rc, _, err = run(["git", "-C", top, "fetch", "-q", "origin"])
        head = git(top, "symbolic-ref", "-q", "--short", "refs/remotes/origin/HEAD")
        refs_ = ["origin/" + integ] if integ else []
        refs_ += [head or "origin/main"]
        ref = next((x for x in refs_ if git(top, "rev-parse", "-q", "--verify", x + "^{commit}")), None)
        if rc != 0 or not ref:
            skip("%s: cannot read origin: %s" % (r["name"], err))
            continue
        if git(top, "cat-file", "-e", "%s:%s" % (ref, LOCK)) is None:
            find("%s: no lean tools (%s lacks %s): open the PR of CHANGELOG.md \"Upgrade to 0.14.0\" step 6 "
                 "(groups per kind: profile.md, \"Tools\"), with --adopt-existing when settings.json already "
                 "holds catalog entries" % (r["name"], ref, LOCK))
        elif git(top, "cat-file", "-e", "HEAD:" + LOCK) is None:
            find("%s: the main checkout lacks the lock and desktop worktree sessions read it there: "
                 "fast-forward it" % r["name"])
        named = [tools[k] for k in tools if r in mapped(k)]
        if not any(t and not t.startswith("<") for t in named):
            find("%s: its PROFILE.md row names no Tools groups" % r["name"])

def check_reportto():
    for r in repos:
        if not git(r["top"], "config", "coordinator.reportTo"):
            find("%s: the agent report guard is off: install-guards.sh --agent <project> \"%s\""
                 % (r["name"], r["top"]))

def check_stalls():
    rc, out, err = script("stall-check.sh", *[r["top"] for r in repos], "--ledger", ledger, "--quiet")
    if rc != 0:
        return skip(err)
    for line in out.splitlines():
        if line.startswith("ASK "):
            find(line + " -> send that worker ONE message: commit and push, then report \"PR ready:\" or \"blocked:\"")
        elif line.startswith("OWNER "):
            find(line + " -> one owner queue line: Stalled: <worker>, <unit> <branch>, <n> uncommitted / <m> unpushed")

def check_giveups():
    since = git(ledger, "log", "-1", "--grep=^audit", "--format=%cs")
    rc, out, err = script("give-ups.sh", *([since] if since else []))
    m = re.match(r"give-ups since (\S+): (\d+)", out)
    if rc != 0 or not m:
        return skip(err)
    if int(m.group(2)) == 0:
        return
    find(out.strip() + ": a rule did not hold: report each line below and fix its cause (the Next message, "
         "the rotation, the agent's report); the same guard again and again is a profile change")
    home = os.environ.get("COORDINATOR_HOME") or os.path.join(os.path.expanduser("~"), ".claude", "coordinator")
    for line in read(home, "give-ups.log").splitlines():
        if line.split(" ", 1)[0] >= m.group(1):
            find(line)

for cid, _ in CHECKS:
    current[0] = cid
    try:
        globals()["check_" + cid]()
    except Exception as e:  # one broken check must not hide the others
        skip("the check failed (%s: %s): look by hand" % (type(e).__name__, e))
try:
    sys.stdout.reconfigure(errors="backslashreplace")
except AttributeError:
    pass
for line in findings + unchecked:
    print(line)
print("audit-check: %d finding(s), %d unchecked" % (len(findings), len(unchecked)))
PY
