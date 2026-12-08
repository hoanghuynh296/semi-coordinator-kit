#!/usr/bin/env bash
# Check a coordination ledger against the rules a machine can check.
# Usage: ledger-lint.sh [--changed] [ledger-dir]            (default: current directory)
#   --changed  stdin holds the NUL-separated names of the files in the commit, relative to
#              ledger-dir (no names: none is in it). The two rules marked (commit) are then errors
#              for those files only and warnings for the rest; without --changed, for all files.
#              Content is read from disk, so a partly staged file is judged as it is there.
#              `git commit --amend` with no ledger change is not re-judged.
#
# Errors (exit 1):
#   - a required file is missing (COORDINATION.md, coordination/{README,PROFILE,ROADMAP,DECISIONS}.md)
#   - COORDINATION.md is longer than MAX_LINES (default 80) or has a prose line over MAX_LINE_LEN (240; table rows are exempt)
#   - COORDINATION.md has no "Updated: YYYY-MM-DD" line
#   - a ledger file holds a session id (local_xxxxxxxx) or a home path (/Users/x, /home/x, C:\Users\x)
#   - a decision id (C-123) is cited in the ledger but has no row in DECISIONS.md, or a row id repeats
#     (a reference written <project>:C-123 with a lowercase project name points at another ledger and is allowed)
#   - a decision in DECISIONS.md written as a bullet instead of a table row
#   - a template placeholder ({{NAME}}) is left in a ledger file
#   - (commit) a finished-work list item older than FINISHED_DAYS days (default 1; 0 = off). Never checked: prose, table rows, the Owner queue, and items with a
#     live marker after the finished word (waits, open, needs, until, check, UNVERIFIED, a #ref)
#     or a "not" before it. An item's date is its newest line's last commit (git blame committer
#     date; an uncommitted line is new); outside git, or for an untracked file, "Updated:".
#   - (commit) a coordination/handover/*.md note is over HANDOVER_MAX_LINES (default 150) lines or
#     HANDOVER_MAX_CHARS (default 10000) characters; HANDOVER_ERROR=0 (default 1) makes it a warning
# Warnings (exit 0):
#   - "Updated:" is older than STALE_DAYS (default 7), or more than a day older than the last
#     commit that touched COORDINATION.md
#   - COORDINATION.md looks like a log (more than HISTORY_MAX lines that describe finished work);
#     the warning lists them oldest first with each line's age in days (same dating as above)
#   - a "delegat..." line in COORDINATION.md carries no date
#   - PROFILE.md still has unfilled <...> fields (not one inside a longer code span or quoted text)
#   - a COORDINATION.md table row that mentions PRs/ahead says "since YYYY-MM-DD" and that date is more than CEILING_DAYS
#     (default 14, the group standard's safety ceiling) ago: the ceiling is passed, so no new
#     feature work in that unit until the open release group is split or finished
#   - the release groups of ROADMAP.md, which a status dashboard reads, are not in this shape:
#       #### Group <name> → vX.Y.Z (large|small)     (a small group may name another target)
#       1. owner/repo#N title                        (or #N; "DONE " or "(blocked on: ...)" may come first)
#     one warning per heading that does not match, per group without a numbered line, and per numbered
#     line that does not start with its issue, and per bullet "- Group <name> → ..." under those
#     sections. A "Group" heading is read when it has an arrow or sits
#     under "Backlog..." or "Release groups"; unfilled template lines are not checked.
#   - a row of the "Reviews due" table in ROADMAP.md is past its review date, misses a field
#     (group, why, measure, review date; only the measure may be "none") or has no readable date
#     (exactly one YYYY-MM-DD). A ROADMAP without the table, and the unfilled template row, are fine.
#   - a row of a "Verification debt" table in ROADMAP.md whose "Waits on" is agent has a "Since" more
#     than 14 days ago, or no readable one (exactly one YYYY-MM-DD). A table without both columns
#     (the old form: What, Where, Verified by) is not checked.
# Release groups are optional: a profile with the old "Integration limit" column and a ROADMAP
# without group headings stay valid (no error, no warning).
#
# Budgets can be set in the environment or in <ledger-dir>/.ledger-lint (KEY=VALUE lines):
#   MAX_LINES, MAX_LINE_LEN, STALE_DAYS, HISTORY_MAX, CEILING_DAYS, FINISHED_DAYS,
#   HANDOVER_MAX_LINES, HANDOVER_MAX_CHARS, HANDOVER_ERROR
set -euo pipefail

mode=all; names=()
if [[ "${1:-}" == "--changed" ]]; then
  mode=changed; shift
  while IFS= read -r -d '' name || [[ -n "$name" ]]; do  # only ledger names: argument size
    case "$name" in COORDINATION.md|coordination/*) names+=("$name") ;; esac
  done
fi
dir="${1:-.}"
[[ -d "$dir" ]] || { echo "ledger dir not found: $dir" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "ledger-lint.sh needs python3" >&2; exit 2; }

python3 -I - "$dir" "${MAX_LINES:-}" "${MAX_LINE_LEN:-}" "${STALE_DAYS:-}" "${HISTORY_MAX:-}" "${CEILING_DAYS:-}" \
  "${FINISHED_DAYS:-}" "${HANDOVER_MAX_LINES:-}" "${HANDOVER_MAX_CHARS:-}" "${HANDOVER_ERROR:-}" \
  "$mode" ${names[@]+"${names[@]}"} <<'PY'
import datetime, os, re, subprocess, sys, unicodedata

root = os.path.abspath(sys.argv[1])
cfg = {"MAX_LINES": 80, "MAX_LINE_LEN": 240, "STALE_DAYS": 7, "HISTORY_MAX": 5, "CEILING_DAYS": 14,
       "FINISHED_DAYS": 1, "HANDOVER_MAX_LINES": 150, "HANDOVER_MAX_CHARS": 10000, "HANDOVER_ERROR": 1}
keys = list(cfg)
rc_file = os.path.join(root, ".ledger-lint")
if os.path.isfile(rc_file):
    with open(rc_file, encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if line and not line.startswith("#") and "=" in line:
                k, v = line.split("=", 1)
                if k.strip() in cfg and v.strip().isdigit():
                    cfg[k.strip()] = int(v.strip())
for key, arg in zip(keys, sys.argv[2:2 + len(keys)]):
    if arg.isdigit():
        cfg[key] = int(arg)

errors, warnings = [], []
def err(msg): errors.append(msg)
def warn(msg): warnings.append(msg)

def norm(name): return unicodedata.normalize("NFC", name.replace(os.sep, "/"))
rest = sys.argv[2 + len(keys):]
changed = None if rest[0] == "all" else {norm(n) for n in rest[1:]}
def err_if_committed(rel, msg):  # a commit is never blocked for a file it does not change
    (err if changed is None or norm(rel) in changed else warn)(msg)

def read(rel):
    try:
        with open(os.path.join(root, rel), encoding="utf-8", errors="replace") as fh:
            return fh.read().splitlines()
    except FileNotFoundError:
        return None

required = ["COORDINATION.md", "coordination/README.md", "coordination/PROFILE.md",
            "coordination/ROADMAP.md", "coordination/DECISIONS.md"]
for rel in required:
    if read(rel) is None:
        err(f"{rel}: missing (create it with init-ledger.sh)")

# Every ledger file: COORDINATION.md plus everything under coordination/.
files = ["COORDINATION.md"]
coord = os.path.join(root, "coordination")
for base, _dirs, names in os.walk(coord):
    for n in sorted(names):
        if n.endswith(".md"):
            files.append(os.path.relpath(os.path.join(base, n), root))

session_id = re.compile(r"\blocal_[0-9a-f]{8}")
home_path = re.compile(r"(/Users/[A-Za-z0-9._-]+|/home/[A-Za-z0-9._-]+|[A-Za-z]:\\Users\\[A-Za-z0-9._-]+)")
placeholder = re.compile(r"\{\{[A-Z][A-Z0-9_]*\}\}")
for rel in files:
    lines = read(rel) or []
    for i, line in enumerate(lines, 1):
        if session_id.search(line):
            err(f"{rel}:{i}: session id (sessions are found by name; ids are machine-specific)")
        m = home_path.search(line)
        if m:
            err(f"{rel}:{i}: home path {m.group(1)} (use a path relative to the workspace)")
        if placeholder.search(line):
            err(f"{rel}:{i}: unfilled template placeholder")

ledger = read("COORDINATION.md")
if ledger is not None:
    if len(ledger) > cfg["MAX_LINES"]:
        err(f"COORDINATION.md: {len(ledger)} lines, budget {cfg['MAX_LINES']} "
            "(delete finished items; rules go to PROFILE.md, next work to ROADMAP.md, reasons to DECISIONS.md)")
    for i, line in enumerate(ledger, 1):
        if len(line) > cfg["MAX_LINE_LEN"] and not re.match(r"^\s*\|.*\|\s*$", line):
            err(f"COORDINATION.md:{i}: line of {len(line)} characters, budget {cfg['MAX_LINE_LEN']} (table rows are exempt; shorten the prose)")
    updated = None
    for line in ledger:
        m = re.match(r"\s*Updated:\s*(\d{4}-\d{2}-\d{2})", line)
        if m:
            updated = m.group(1)
            break
    if updated is None:
        err("COORDINATION.md: no 'Updated: YYYY-MM-DD' line")
    else:
        try:
            age = (datetime.date.today() - datetime.date.fromisoformat(updated)).days
            if age > cfg["STALE_DAYS"]:
                warn(f"COORDINATION.md: 'Updated: {updated}' is {age} days old")
            try:
                out = subprocess.run(["git", "-C", root, "log", "-1", "--format=%cs", "--", "COORDINATION.md"],
                                     capture_output=True, text=True, timeout=10).stdout.strip()
                if out:
                    lag = (datetime.date.fromisoformat(out) - datetime.date.fromisoformat(updated)).days
                    if lag > 1:
                        warn(f"COORDINATION.md: 'Updated: {updated}' is {lag} days older than its last commit ({out}); bump it")
            except (OSError, ValueError, subprocess.SubprocessError):
                pass
        except ValueError:
            err(f"COORDINATION.md: 'Updated: {updated}' is not a date")
    history = re.compile(r"\b(merged|released|RELEASED|DONE|done)\b")
    hits = [i for i, line in enumerate(ledger, 1) if history.search(line) and not line.lstrip().startswith("|---")]
    # Each line's date: its last commit (git blame; an uncommitted line is new), else "Updated:".
    line_date = {}
    if hits:
        try:
            r = subprocess.run(["git", "-C", root, "blame", "--line-porcelain", "--", "COORDINATION.md"],
                               capture_output=True, text=True, timeout=10)
            if r.returncode == 0:
                n, when = 0, None
                for bl in r.stdout.splitlines():
                    if bl.startswith("committer-time "):
                        when = datetime.date.fromtimestamp(int(bl.split()[1]))
                    elif bl.startswith("\t"):
                        n += 1
                        if when is not None:
                            line_date[n] = when
                        when = None
        except (OSError, ValueError, subprocess.SubprocessError):
            line_date = {}
    fallback = None
    if not line_date and updated:
        try:
            fallback = datetime.date.fromisoformat(updated)
        except ValueError:
            pass
    today = datetime.date.today()
    def age_of(nums):
        ds = [d for d in (line_date.get(n, fallback) for n in nums) if d is not None]
        return (today - max(ds)).days if ds else None
    if len(hits) > cfg["HISTORY_MAX"]:
        aged = sorted(((age_of([i]), i) for i in hits), key=lambda t: (-(t[0] if t[0] is not None else -1), t[1]))
        listed = ", ".join(f"line {i} ({a} days)" if a is not None else f"line {i}" for a, i in aged[:8])
        more = "..." if len(aged) > 8 else ""
        warn(f"COORDINATION.md: {len(hits)} lines describe finished work, oldest first: {listed}{more}; "
             "the ledger holds live state only")
    if hits and cfg["FINISHED_DAYS"] > 0:
        item_re = re.compile(r"\s*([-*+]|\d+[.)])\s")
        live = re.compile(r"\b(waits?|waiting|open|needs?|until|check\w*|UNVERIFIED)\b|#\d+")
        section, sect_of = "", {}
        for i, line in enumerate(ledger, 1):
            h = re.match(r"\s*#+\s*(.*)", line)
            if h:
                section = h.group(1).strip().lower()
            sect_of[i] = section
        def cont(n):  # a continuation line of a multi-line item: indented, not blank, not an item
            l = ledger[n - 1]
            return bool(l.strip()) and l[:1] in " \t" and not item_re.match(l)
        seen_items = set()
        for i in hits:
            k = i
            while k > 1 and cont(k):
                k -= 1
            if k in seen_items or not item_re.match(ledger[k - 1]) or sect_of[k].startswith("owner queue"):
                continue  # prose, table rows and the Owner queue are live state
            seen_items.add(k)
            nums = [k]
            while nums[-1] < len(ledger) and cont(nums[-1] + 1):
                nums.append(nums[-1] + 1)
            text = " ".join(ledger[n - 1] for n in nums)
            m = history.search(text)
            if re.search(r"\bnot\s+(yet\s+)?$", text[:m.start()]) or live.search(text[m.end():]):
                continue  # "not done", or something still waits on it
            a = age_of(nums)
            if a is not None and a > cfg["FINISHED_DAYS"]:
                err_if_committed("COORDINATION.md", f"COORDINATION.md:{k}: finished work {a} days old (FINISHED_DAYS {cfg['FINISHED_DAYS']}); "
                    "delete it (history is in git), or set FINISHED_DAYS=0 in .ledger-lint to turn this check off")
    for i, line in enumerate(ledger, 1):
        m = re.match(r"\s*\|", line)
        s = re.search(r"since\s+(\d{4}-\d{2}-\d{2})", line) if m and re.search(r"ahead|PRs?\b", line) else None
        if s:
            try:
                age = (today - datetime.date.fromisoformat(s.group(1))).days
                if age > cfg["CEILING_DAYS"]:
                    warn(f"COORDINATION.md:{i}: unit ahead of its release since {s.group(1)} ({age} days, "
                         f"safety ceiling {cfg['CEILING_DAYS']}); split the open group or finish it, then release")
            except ValueError:
                pass
    for i, line in enumerate(ledger, 1):
        if re.search(r"delegat", line, re.I) and not line.lstrip().startswith("#") \
           and not re.search(r"\d{4}-\d{2}-\d{2}", line) and not re.search(r"\bnone\b", line, re.I):
            warn(f"COORDINATION.md:{i}: a delegation without a date")

for rel in files:
    if not rel.startswith(os.path.join("coordination", "handover") + os.sep):
        continue
    try:
        with open(os.path.join(root, rel), encoding="utf-8", errors="replace") as fh:
            text = fh.read()
    except OSError:
        continue
    nl, nc = len(text.splitlines()), len(text)
    if nl > cfg["HANDOVER_MAX_LINES"] or nc > cfg["HANDOVER_MAX_CHARS"]:
        msg = (f"{rel}: {nl} lines, {nc} characters, budget {cfg['HANDOVER_MAX_LINES']} lines / "
               f"{cfg['HANDOVER_MAX_CHARS']} characters; knowledge goes to the unit's docs, the note keeps what is in flight")
        if cfg["HANDOVER_ERROR"]:
            err_if_committed(rel, msg + " (HANDOVER_ERROR=0 in .ledger-lint makes this a warning)")
        else:
            warn(msg)

decisions = read("coordination/DECISIONS.md")
if decisions is not None:
    defined = []
    for line in decisions:
        m = re.match(r"\s*\|\s*(C-\d+)\s*\|", line)
        if m:
            defined.append(m.group(1))
    for i, line in enumerate(decisions, 1):
        if re.match(r"\s*[-*]\s*\**C-\d+", line):
            err(f"coordination/DECISIONS.md:{i}: a decision as a bullet; write a table row: "
                "| C-NNN | YYYY-MM-DD | owner or coordinator | units it binds | the decision |")
    seen = set()
    for d in defined:
        if d in seen:
            err(f"coordination/DECISIONS.md: {d} has more than one row")
        seen.add(d)
    cited = {}
    for rel in files:
        if rel == "coordination/DECISIONS.md":
            continue
        for i, line in enumerate(read(rel) or [], 1):
            # <project>:C-NNN points at another ledger; strip those, then every bare id must exist here
            bare = re.sub(r"(?<![\w.:/-])[a-z0-9][\w.-]*:C-\d+\b", " ", line)
            for d in re.findall(r"(?<![\w-])C-\d+\b", bare):
                cited.setdefault(d, f"{rel}:{i}")
    for d, where in sorted(cited.items()):
        if d not in seen:
            err(f"{where}: {d} is cited but has no row in coordination/DECISIONS.md")

profile = read("coordination/PROFILE.md")
if profile is not None:
    field = r"<[a-z][^<>|]*>"
    # A <...> inside a longer code span or quoted text is prose (`Context: <k tokens>`); a span or
    # quote that is only the field (`<develop>`) is not. A span may wrap onto one more text line.
    wrap = r"(?:\n(?![ \t]*(?:$|[-*+|#]|\d+\.)))?"
    span = re.compile(rf'([`"])((?:(?!\1)[^\n])*{wrap}(?:(?!\1)[^\n])*)\1', re.M)
    def prose(m):
        if re.fullmatch(field, m.group(2).strip()) or not re.search(field, m.group(2)):
            return m.group(0)
        return "\n" * m.group(0).count("\n")  # keep the line numbers
    text = span.sub(prose, "\n".join(profile))
    unfilled = [i for i, line in enumerate(text.split("\n"), 1) if re.search(field, line)]
    if unfilled:
        warn(f"coordination/PROFILE.md: {len(unfilled)} lines still have <...> fields to fill")

roadmap = read("coordination/ROADMAP.md")

# ROADMAP.md readers for the three checks below (warnings only).
def cells_of(line):
    row = re.sub(r"^\||(?<!\\)\|$", "", line.strip())
    return [c.strip().strip("`*_ ") for c in re.split(r"(?<!\\)\|", row)]
def is_rule(line):
    return bool(re.fullmatch(r"\s*\|[\s:|-]*", line)) and "-" in line
def strip_comments(line, inside):  # (the line without its comments, whether one stays open); linear
    code = not inside and re.match(r" {4}| {0,3}\t", line)  # indented code opens no comment
    out, pos = [], 0
    while True:
        if inside:
            end = line.find("-->", pos)
            if end < 0:
                return "".join(out), True
            pos, inside = end + 3, False
        start = line.find("<!--", pos)
        end = line.find("-->", start + 4) if start >= 0 else -1
        if end < 0:  # no comment left, or one that does not close here: it opens only at the line's start
            opens = start >= 0 and not code and not ("".join(out) + line[pos:start]).strip()
            out.append(line[pos:start] if opens else line[pos:])
            return "".join(out), opens
        out.append(line[pos:start])
        pos = end + 3
def visible(roadmap):  # (line number, line) outside code fences, without comments
    fence, comment = "", False
    for i, line in enumerate(roadmap, 1):
        if fence:
            if line.strip().startswith(fence) and set(line.strip()) == {fence[0]}:
                fence = ""
            continue
        line, comment = strip_comments(line, comment)
        m = re.match(r"\s*(`{3,}(?=[^`]*$)|~{3,})", line)
        if m:
            fence = m.group(1)
            continue
        yield i, line
def table_rows(roadmap, title):  # (line number, "section" | "header" | "row", cells) under that heading
    level = 0
    for i, line in visible(roadmap):
        h = re.match(r"\s*(#{1,6})(?:\s+(.*))?$", line)
        if h:
            if re.match(title + r"\b", (h.group(2) or "").strip(), re.I):
                level = len(h.group(1))
                yield i, "section", []
            elif len(h.group(1)) <= level:
                level = 0
            continue
        if not level or not re.match(r"\s*\|", line) or is_rule(line):
            continue
        header = i < len(roadmap) and is_rule(roadmap[i])
        yield i, "header" if header else "row", cells_of(line)
def columns(cells, names):  # by exact name, then by the patterns in order of preference; each column once
    cols = {f: next((n for n, c in enumerate(cells) if c.lower() == f), None) for f in names}
    for f, patterns in names.items():
        for p in patterns:
            if cols[f] is None:
                cols[f] = next((n for n, c in enumerate(cells)
                                if n not in cols.values() and re.search(p, c, re.I)), None)
    return cols
def cell(cells, n):
    return cells[n] if n is not None and n < len(cells) else ""
def one_date(text):  # the one YYYY-MM-DD in the text, else None
    dates = re.findall(r"(?<![\w-])[0-9]{4}-[0-9]{2}-[0-9]{2}(?![\w-])", text)
    try:
        return datetime.date.fromisoformat(dates[0]) if len(dates) == 1 else None
    except ValueError:
        return None

# "Reviews due": released large groups to look at again.
def check_reviews(roadmap):
    names = {"group": [r"\bgroup\b"], "why": [r"\bwhy\b|\breason\b"], "measure": [r"\bmeasure[sd]?\b"],
             "review date": [r"\bdue\b", r"\breview\s+(date|by|on|at)$", r"^(next\s+)?review$",
                             r"\bdate\b", r"\breview\b"]}
    fields = list(names)
    default = {f: n for n, f in enumerate(fields)}
    today = datetime.date.today()
    def unfilled(cell):  # empty, or only template fields: "<unit>: <group> v<X.Y.Z>"
        return bool(re.fullmatch(r"[\s:v]*", re.sub(r"<(?![a-z]+://)[A-Za-z][^<>]*>", "", cell)))
    cols = default
    for i, kind, cells in table_rows(roadmap, "reviews due"):
        if kind == "section":
            cols = default
            continue
        if kind == "header":
            cols = columns(cells, names)
            for f in fields:  # a name nobody knows: by position
                if cols[f] is None and default[f] not in cols.values():
                    cols[f] = default[f]
            continue
        if all(unfilled(c) for c in cells):
            continue  # an empty row, or the template's
        val = {f: cell(cells, cols[f]) for f in fields}
        missing = [f for f in fields if unfilled(val[f]) or re.fullmatch(r"[-–—?]+|tbd|todo|n/a", val[f], re.I)
                   or (f != "measure" and val[f].lower() == "none")]
        if missing:
            warn(f"coordination/ROADMAP.md:{i}: a review row without its {', '.join(missing)} "
                 "(write none only for the measure)")
        if "review date" in missing:
            continue
        due = one_date(val["review date"])
        if due is None:
            warn(f"coordination/ROADMAP.md:{i}: review date '{val['review date']}' is not readable (one YYYY-MM-DD)")
        elif due < today:
            warn(f"coordination/ROADMAP.md:{i}: review of '{val['group']}' was due {due} "
                 f"({(today - due).days} days ago); review it, then delete the row or set a new date")

# "Verification debt": a row that only waits on an agent must not age unseen.
def check_debt(roadmap):
    names = {"waits on": [r"\bwait(s|ing)?[\s_-]+(on|for)\b"], "since": [r"\bsince\b"],
             "unit": [r"\bunit\b"], "what": [r"\bwhat\b|\bclaim\b"]}
    max_days, today, cols = 14, datetime.date.today(), columns([], names)
    for i, kind, cells in table_rows(roadmap, "verification debt"):
        if kind != "row":
            cols = columns(cells, names)  # none after a section heading
            continue
        if cols["waits on"] is None or cols["since"] is None:
            continue  # the old form
        if not re.match(r"(an?\s+|any\s+)?agents?\b(?!-)", cell(cells, cols["waits on"]), re.I):
            continue
        since = one_date(cell(cells, cols["since"]))
        row = f"debt '{cell(cells, cols['what'])[:80]}'" + (f" of {cell(cells, cols['unit'])}" if cell(cells, cols["unit"]) else "")
        if since is None:
            warn(f"coordination/ROADMAP.md:{i}: {row} waits on an agent without a readable Since (one YYYY-MM-DD)")
        elif (today - since).days > max_days:
            warn(f"coordination/ROADMAP.md:{i}: {row} waits on an agent since {since} "
                 f"({(today - since).days} days, limit {max_days}); put it first in the unit's backlog")

# Release groups: the dashboard reads progress from these lines plus the issues' state on GitHub.
def check_groups(roadmap):
    shape = "#### Group <name> → vX.Y.Z (large|small)"
    def template(text):  # still holds a template field such as <name> or <owner/repo#N title>
        return re.search(r"<(?![a-z]+://)[A-Za-z][^<>]*>", text)
    section, group = "", None  # group: [line number, name, numbered lines] of the open group
    def close():
        if group and not group[2]:
            warn(f"coordination/ROADMAP.md:{group[0]}: group '{group[1]}' has no numbered issue lines; "
                 "list each of its issues, merged ones too, as: N. owner/repo#N title")
    for i, line in visible(roadmap):
        h = re.match(r" {0,3}(#{1,6})(?:\s+(.*))?$", line)
        if h:
            level, title = len(h.group(1)), (h.group(2) or "").strip()
            if level > 4:
                continue  # a sub-heading stays inside its group
            close()
            group = None
            if level <= 2:
                section = title
            g = re.match(r"Group\s+(\S.*)", title)
            # outside the backlog, only a heading with an arrow is a release group ("Group findings" is not)
            if not g or not (re.search(r"→|->", title) or re.match(r"(Backlog|Release groups)\b", section, re.I)):
                continue
            if template(re.sub(r"->", "→", title)):
                continue
            m = re.fullmatch(r"(.*\S)\s*(?:→|->)\s*(\S.*?)\s*\((large|small)\)", g.group(1))
            group = [i, m.group(1) if m else re.split(r"\s*(?:→|->|\()", g.group(1))[0], 0]
            if not re.search(r"\((large|small)\)", title):
                warn(f"coordination/ROADMAP.md:{i}: a release group heading needs its size: {shape}")
            elif level != 4 or not m:
                warn(f"coordination/ROADMAP.md:{i}: write this release group heading as: {shape}, with nothing "
                     "after the size; a small group may name another target, such as: rides the next release")
            elif m.group(3) == "large" and not re.fullmatch(r"v\d+\.\d+\.\d+", m.group(2)):
                warn(f"coordination/ROADMAP.md:{i}: a large group needs a version as its target "
                     f"(vX.Y.Z), not '{m.group(2)}'")
            continue
        bullet = re.match(r"\s*[-*+]\s+[*_]*Group\s+[^:]*?(?:→|->)", line)
        if bullet and re.match(r"(Backlog|Release groups)\b", section, re.I) and not template(bullet.group().replace("->", "→")):
            warn(f"coordination/ROADMAP.md:{i}: a release group written as a bullet; write each group "
                 "as a #### heading with numbered issue lines")
            continue
        item = group and re.match(r"\d+\.\s+(.*)", line)
        if not item:
            continue
        group[2] += 1
        text = re.sub(r"^(?:DONE\s+|\(blocked on:[^()]*\)\s*)+", "", item.group(1))
        if not template(text) and not re.match(r"(?:[\w.-]+/[\w.-]+)?#\d+(?=$|[\s:,;]|\.(?!\w))", text):
            warn(f"coordination/ROADMAP.md:{i}: a group's numbered line must start with its issue "
                 "(owner/repo#N or #N), then the title")
    close()

if roadmap is not None:
    for title, check in (("Release groups", check_groups), ("Reviews due", check_reviews),
                         ("Verification debt", check_debt)):
        try:
            check(roadmap)
        except Exception as e:  # a reminder must never refuse a commit
            warn(f"coordination/ROADMAP.md: '{title}' could not be checked ({type(e).__name__}: {e})")

try:  # a message quotes ledger text: a locale that cannot print it must not fail the lint
    sys.stdout.reconfigure(errors="backslashreplace")
except AttributeError:
    pass
for w in warnings:
    print(f"warning: {w}")
for e in errors:
    print(f"error: {e}")
print(f"ledger-lint: {len(errors)} error(s), {len(warnings)} warning(s)")
sys.exit(1 if errors else 0)
PY
