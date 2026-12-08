#!/usr/bin/env python3
"""process-report: what did the agent process cost, per issue and per PR, in one time window?

Usage:
  process-report.py fetch OWNER/REPO --since ISO --out prs.json        (needs gh; keep it out of git)
  process-report.py report DIR|FILE... --since ISO --until ISO [--prs prs.json]
                    [--generated REGEX] [--json]

`report` reads Claude Code transcripts (read-only, no network). DIR is a transcript folder, read with
its subagents. Run it once per product repo. Its output holds numbers, ids and models only: no
transcript text, titles, branches or paths. Both bounds of the window are UTC and in the past, so
a run can be repeated: measure before a process change and after it with the same command. Rules:
  cost      list-price USD equivalent (PRICES below); a ratio for comparing, not a bill
  calls     one per message id over ALL files; a forked session's copies count in the original
  context   input + cache write + cache read of one call; "over" is more than 250,000
  effort    the `effort` the transcript records per call, never the start parameters
  issue     the session title at that point ("Agent: x #12"), checked against the branch's PR;
            subagents follow the session that launched them; a coordinator's subagent goes to its
            PR's issue when that PR names exactly one
  round     a reviewer launched or resumed on a commit not reviewed before (two reviewers on one
            head are one round); a launch that names no commit counts, and a resume
            that names none counts when it asks for a re-review
  ready     distinct head SHAs an agent reported as "PR ready" for a PR; it also rises for a red CI
            or a merge of the base; a "PR ready" with no PR number goes to data.ready_without_pr
  not attributable  no issue, several, or a title that disagrees with the branch's PR (with the
            reason); a coordinator's own cost is always here. Issues + not attributable = total.
            References to another repo are ignored; "PR #12 of o/other" is read as this repo's 12.
  unpriced  a model without a price is listed under unpriced_calls at cost 0: add it, run again
  compare   issues of the same kind (feature or fix / hand-written lines: S to 200, M to 600, L to
            1500, XL), without partial (work outside the window) or unpriced ones:
            median_issue_cost_complete does both and takes only issues with a merged PR
  PR size   additions + deletions; GENERATED below is left out (--generated adds a pattern), tests
            count; release, back-merge and long-lived heads and release titles are excluded
Limits: a run over several repos without --prs merges equal issue numbers (then only the by-role,
over-250k and ready figures are usable). Reviews done in a session of their own, and all Antigravity
work, are not in these transcripts: averages are biased; say so in a report. prs.json holds titles,
branches and paths: keep it out of git.
Python 3 standard library only.
"""
import argparse, collections, datetime, glob, json, os, re, statistics, subprocess, sys

OVER = 250_000
# $ per million tokens: input, output, cache read. Cache write: 1.25 x input (5 min), 2 x (1 hour).
PRICES = {"claude-fable-5-2": (8, 40, .2), "claude-opus-5-5": (4, 20, .2),
          "claude-sonnet-5-5": (2, 10, .1), "claude-haiku-5-5": (.1, .5, .01)}
LONG = {"claude-haiku-5-5": (100_000, 5)}  # dearer above this prompt size
GENERATED = (r"(^|/)(package-lock\.json|npm-shrinkwrap\.json|pnpm-lock\.yaml|yarn\.lock|bun\.lockb?|uv\.lock"
             r"|poetry\.lock|Cargo\.lock|go\.sum|Gemfile\.lock|composer\.lock)$"
             r"|(^|/)(generated|__generated__|__snapshots__|node_modules|dist|vendor)/"
             r"|\.(gen|generated|min)\.\w+$|\.(snap|csv|tsv|jsonl|svg|map)$|(^|/)openapi\.json$")
LONG_LIVED = r"(main|master|develop|dev|staging|production)"
RELEASE_HEAD = r"(release/|release-v?\d|back-?merge\b)|" + LONG_LIVED + "$"  # a long-lived head: develop -> main, main -> develop
RELEASE_TITLE = r"(chore\W{0,3})?(release:? v?\d+(\.\d|\b)|back-?merge\b.*(\bv?\d|\binto\b)|merge " + LONG_LIVED + r" into\b)"
OPEN_PR = r"\b(?:PRs?|pull requests?)\b"
# A repo name starts at a word start and is at most 100 characters a part: one long word is read in linear time.
REF = (r"(?:https?://github\.com/(?P<url>[\w.-]+/[\w.-]+)/(?:issues|pull)/|"
       r"(?:(?<![\w.-])(?P<repo>[\w.-]{1,100}(?:/[\w.-]{1,100})?)|(?<![\w/.-]))#)(?P<n>\d+)\b")
PLAIN = re.sub(r"\(\?P<\w+>", "(?:", REF)
NOTE = r"(?:[ \t]*\([^)\n]*\))?"  # "#1 (part 1)": a note after a number
SEP = r"(?:\s*(?:[,&/+;]|\band\b|\bor\b)+\s*(?:(?:and|or)\s+)?|[ \t]+)"  # , & / + ; and or, or just a space
LIST = PLAIN + NOTE + "(?:" + SEP + PLAIN.replace(r"(?<![\w/.-])", "") + NOTE + ")*"  # "#1/#2": the / is no word before #2
KEYWORDS = r"\b(?:close[sd]?|fix(?:e[sd])?|resolve[sd]?|refs?|part of)\b:?\s+(" + LIST + ")"
NOT_REPO = {"pr", "prs", "issue", "issues", "request", "task", "bug"}  # "PR#10" names no repo


def die(text, code):
    print(f"process-report: {text}", file=sys.stderr)
    sys.exit(code)


def when(ts):
    """Seconds since the epoch of a UTC `...Z` time, or None. (As text, "00.5Z" sorts before "00Z".)"""
    try:
        if re.match(r"\d{4}-\d\d-\d\dT\d\d:\d\d(:\d\d(\.\d+)?)?Z$", ts or ""):
            whole, _, part = ts[:-1].partition(".")
            fmt = "%Y-%m-%dT%H:%M:%S" if whole.count(":") == 2 else "%Y-%m-%dT%H:%M"
            return datetime.datetime.strptime(whole + "+0000", fmt + "%z").timestamp() + float("0." + (part or "0"))
    except ValueError:
        pass
    return None


def refs_in(text, repo):
    """Issue or PR numbers of this repo in a text, in order; references to another repo are dropped."""
    out = []
    for m in re.finditer(REF, re.sub(r"(?<=\d)/(?=#)", " ", text)):
        name = m["url"] or (m["repo"] if (m["repo"] or "").lower() not in NOT_REPO else None)
        mine = not name or not repo or name.lower() in (repo.lower(), repo.lower().split("/")[-1])
        out += [int(m["n"])] if mine else []
    return out


def notes_out(text):
    return re.sub(r"\([^)\n]*\)", "", text)


def pr_numbers(text, repo=""):
    """The PR(s) a message is about: "PR 198", "PRs #1 and #2", "PR ready: 198", a pull URL.
    "PR #12 of o/other" is taken as this repo's PR 12 (the repo after "of" is not read); "PR 2 of 4" is a part, none."""
    first = text.split("\n")[0]
    if re.match(r"PR ready", first):  # its link beats an issue number in front of it
        urls = [u.group(0) for u in re.finditer(r"https?://github\.com/[\w./-]+/pull/\d+", first)]
        if urls:
            return refs_in(urls[0], repo)
        # a bare number only where a PR number stands ("PR ready: 5 fixes" is none); then "PR 12" beats "#5" before it
        m = re.match(r"PR ready\W*?(?<!\d)(\d{1,6})\b(?=\s*(?:$|[,;:(]|\.(?!\d)|head\b|at\s+[0-9a-f]{7}|[-\u2013\u2014]\s|[0-9a-f]{7}))", first)
        return [int(m.group(1))] if m else explicit_prs(first, repo) or refs_in(first, repo)[:1]
    return explicit_prs(text, repo)


def explicit_prs(text, repo):
    for m in re.finditer(OPEN_PR + r"[\s:-]*(?:(?P<list>" + LIST + r")|#?(?P<bare>\d{1,6})\b(?!\.\d)(?!\s+of\s+[#\d]))"
                         r"|(?P<url>https?://github\.com/[\w./-]+/pull/\d+)|(?<![\w/])pull/(?P<path>\d+)", text, re.I):
        bare = m["bare"] or m["path"]  # "PR 2 of 4" is a part, not a number
        found = [int(bare)] if bare else refs_in(notes_out(m["list"] or m["url"]), repo)
        if found:
            return found
    return []


def fetch(a):
    since = when(a.since)
    if since is None:
        die("--since must be a UTC time like 2026-01-31T00:00:00Z", 2)

    def gh(path):
        try:
            r = subprocess.run(["gh", "api", path], capture_output=True, text=True, timeout=60)
            if r.returncode:
                die(f"gh api {path}: {r.stderr.strip()}", 1)
            return json.loads(r.stdout)
        except (OSError, ValueError, subprocess.TimeoutExpired) as e:
            die(f"gh api {path}: {e}", 1)
    prs, page = [], 1
    while True:
        batch = gh(f"repos/{a.repo}/pulls?state=all&sort=updated&direction=desc&per_page=100&page={page}")
        fresh = [p for p in batch if when(p["updated_at"]) >= since]
        for p in fresh:
            files, n = [], 1
            while p["merged_at"]:
                part = gh(f"repos/{a.repo}/pulls/{p['number']}/files?per_page=100&page={n}")
                files += [[f["filename"], f["additions"] + f["deletions"]] for f in part]
                if len(part) < 100:
                    break
                n += 1
            if len(files) >= 3000:
                print(f"warning: PR {p['number']} lists {len(files)} files, the API's limit; its size is too low", file=sys.stderr)
            prs.append({"repo": a.repo, "number": p["number"], "title": p["title"], "body": p["body"] or "", "head": p["head"]["ref"],
                        "base": p["base"]["ref"], "merged_at": p["merged_at"], "files": files})
        if len(fresh) < 100:
            break
        page += 1
    with open(a.out, "w") as f:
        json.dump(prs, f)
    print(f"{len(prs)} PRs updated since {a.since}")


def size_class(lines):
    return "S" if lines <= 200 else "M" if lines <= 600 else "L" if lines <= 1500 else "XL"


def load_prs(path, extra):
    out = {}
    try:
        rule = re.compile(GENERATED + (f"|{extra}" if extra else ""))
        raw = json.load(open(path)) if path else []
    except (OSError, ValueError, re.error) as e:
        die(e, 2)
    repo = next((p.get("repo") or "" for p in raw), "")
    for p in raw:
        refs = set(refs_in(p["title"], repo)).union(*(refs_in(notes_out(m), repo) for m in re.findall(KEYWORDS, p["body"], re.I)))
        hand = sum(n for f, n in p["files"] if not rule.search(f))
        fix = re.match(r"(fix|hotfix)\b", p["title"], re.I) or re.match(r"(fix|hotfix)/", p["head"])
        out[p["number"]] = {"pr": p["number"], "head": p["head"], "merged_at": when(p["merged_at"]), "refs": refs,
                            "hand": hand, "generated": sum(n for _, n in p["files"]) - hand, "type": "fix" if fix else "feature",
                            "excluded": bool(re.match(RELEASE_TITLE, p["title"], re.I) or re.match(RELEASE_HEAD, p["head"], re.I))}
    for p in out.values():  # "#N" in a title may be another PR
        p["refs"] -= set(out)
    return out, repo


class Transcript:
    """One .jsonl file: its calls (by message id), tool launches and messages sent."""
    def __init__(self, path):
        self.path, self.sub = path, "/subagents/" in path
        self.session = os.path.basename(path.split("/subagents/")[0] if self.sub else path[:-6])
        self.agent = os.path.basename(path)[6:-6] if self.sub else None
        self.meta = {}
        if self.sub and os.path.exists(path[:-6] + ".meta.json"):
            try:
                self.meta = json.load(open(path[:-6] + ".meta.json"))
            except ValueError:
                pass
        self.calls, self.launches, self.sends, self.no_usage, self.synthetic, self.bad = {}, {}, {}, set(), set(), 0
        title = first = None
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                try:
                    r = json.loads(line)
                except ValueError:
                    self.bad += bool(line.strip())
                    continue
                if r.get("type") == "custom-title":
                    title = r.get("customTitle") or title
                    first = first or title
                m = r.get("message") or {}
                # other rows (api-request-blob) repeat assistant messages without usage or time
                if r.get("type") != "assistant" or not isinstance(m, dict):
                    continue
                mid, where = m.get("id") or r.get("uuid"), dict(
                    ts=when(r.get("timestamp")) or 0, title=title, branch=r.get("gitBranch"), sid=r.get("sessionId"))
                if m.get("model") == "<synthetic>":
                    self.synthetic.add(mid)
                elif isinstance(m.get("usage"), dict):
                    old = self.calls.get(mid, {})  # streamed duplicates: last usage wins
                    self.calls[mid] = {**where, "id": mid, "model": m.get("model") or "unknown", "usage": m["usage"],
                                       "ts": old.get("ts") or where["ts"],
                                       "effort": r.get("effort") or r.get("perTurnEffort") or old.get("effort") or "unknown"}
                else:
                    self.no_usage.add(mid)
                for c in m.get("content") if isinstance(m.get("content"), list) else []:
                    if not isinstance(c, dict) or c.get("type") != "tool_use":
                        continue
                    i, rec = c.get("input") or {}, {**where, "file": self}
                    if c.get("name") in ("Agent", "Task"):
                        self.launches[c["id"]] = {**rec, "type": str(i.get("subagent_type")),
                                                  "text": f"{i.get('description', '')}\n{str(i.get('prompt', ''))[:600]}"}
                    elif str(c.get("name")).lower().replace("_", "").endswith("sendmessage"):
                        self.sends[c["id"]] = {**rec, "to": str(i.get("to") or i.get("session_id")), "text": str(i.get("message") or "")}
        for rec in [*self.calls.values(), *self.launches.values(), *self.sends.values()]:
            rec["title"] = rec["title"] or first  # before the first title row
        self.no_usage -= set(self.calls)


def role_of(title):
    t = (title or "").lower()
    return "agent" if t.startswith("agent:") else "coordinator" if t.startswith("coordinator:") else "other"


def cost_of(c):
    u = c["usage"]
    n = lambda k: u.get(k) or 0
    cw, cr, inp = n("cache_creation_input_tokens"), n("cache_read_input_tokens"), n("input_tokens")
    c["ctx"] = inp + cw + cr
    c["out"] = n("output_tokens")
    key = next((k for k in PRICES if c["model"].startswith(k)), None)
    if not key:
        return None
    p_in, p_out, p_cr = PRICES[key]
    hour = (u.get("cache_creation") or {}).get("ephemeral_1h_input_tokens") or 0
    limit, factor = LONG.get(key, (0, 1))
    usd = inp * p_in + c["out"] * p_out + cr * p_cr + (cw - hour) * p_in * 1.25 + hour * p_in * 2
    return usd * (factor if limit and c["ctx"] > limit else 1) / 1e6


def opening(text, size=160):
    """The start of a message, without a cut last word (a cut "#198" reads as another PR)."""
    return text if len(text) <= size else (text[:size].rsplit(None, 1) or [""])[0]


def originals(files, table):
    """{id: (file, record)} of one table over all files; a fork's copies give way to the session that wrote them."""
    out, copies = {}, 0
    for f in files:
        for k, rec in getattr(f, table).items():
            copies += k in out
            if k not in out or (rec["sid"] == f.session and out[k][1]["sid"] != out[k][0].session):
                out[k] = (f, rec)
    return out, copies


def shas(text):
    return {s[:7] for s in re.findall(r"\b(?=[0-9a-f]*\d)(?=[0-9a-f]*[a-f])[0-9a-f]{7,40}\b", text)}


class Attribution:
    def __init__(self, files, prs, repo=""):
        self.prs, self.repo = prs, repo
        self.branches = collections.defaultdict(set)
        for p in prs.values():
            if not p["excluded"]:
                self.branches[p["head"]] |= p["refs"]
        self.launches, self.sends = ({k: rec for k, (_, rec) in originals(files, t)[0].items()} for t in ("launches", "sends"))
        self.agents = {f.agent: f for f in sorted(files, key=lambda f: bool(f.meta)) if f.sub}  # a fork's copy has no meta
        self.to = collections.defaultdict(list)
        for s in sorted(self.sends.values(), key=lambda s: s["ts"]):
            self.to[s["to"]].append(s)

    def main(self, rec):
        """(role, issue, reason) of a point in a main session."""
        role, nums = role_of(rec["title"]), set(map(int, re.findall(r"#(\d+)", rec["title"] or "")))
        if role != "agent":
            return role, None, f"{role} session"
        refs = self.branches.get(rec["branch"], set())
        if len(nums) > 1:
            return role, None, "title names several issues"
        if nums and refs and not nums & refs:
            return role, None, "title and the branch's PR name different issues"
        one = nums or refs
        return (role, next(iter(one)), None) if len(one) == 1 else (role, None, "no single issue in title or PR")

    def prs_of(self, f):
        """PR numbers a subagent was launched or resumed for."""
        l = self.launches.get(f.meta.get("toolUseId"))
        texts = ([l["text"]] if l else [f.meta.get("description") or ""]) + [opening(s["text"]) for s in self.to[f.agent]]
        return {n for t in texts for n in pr_numbers(t, self.repo)}

    def sub(self, f, depth=0):
        f = self.agents.get(f.agent, f)
        l = self.launches.get(f.meta.get("toolUseId"))
        if not l or depth > 8:
            return "other", None, "subagent with no known launch"
        role, issue, why = self.sub(l["file"], depth + 1) if l["file"].sub else self.main(l)
        if issue:
            return role, issue, None
        numbers = self.prs_of(f)
        refs = set().union(*(self.prs[n]["refs"] for n in numbers if n in self.prs))
        if len(refs) == 1 and all(n in self.prs for n in numbers):
            return role, next(iter(refs)), None
        return role, None, f"subagent of: {why}" if len(refs) < 2 else "subagent worked on several issues"


def add(d, key, c):
    e = d.setdefault(key, {"calls": 0, "cost": 0.0, "over": 0.0})
    e["calls"] += 1
    e["cost"] += c["cost"]
    e["over"] += c["cost"] if c["ctx"] > OVER else 0


def rounds(at, inside):
    """Per PR: reviewer passes and the heads reported ready. Returns (per PR, ready PRs per session, reviews of no known PR,
    "PR ready" reports with no PR number)."""
    first = lambda text: next(iter(pr_numbers(text, at.repo)), None)
    per = collections.defaultdict(lambda: {"review_rounds": 0, "ready": set(), "seen": set()})
    events = {k: (l["ts"], l["text"], None) for k, l in at.launches.items() if "reviewer" in l["type"]}
    for agent, f in at.agents.items():
        l = at.launches.get(f.meta.get("toolUseId"))
        if l and "reviewer" in l["type"]:
            events.update({k: (s["ts"], s["text"][:600], first(l["text"])) for k, s in at.sends.items() if s["to"] == agent})
    unknown = 0
    for ts, text, resumed in sorted(events.values(), key=lambda e: e[0]):
        pr = first(opening(text)) or resumed or first(text)
        if not pr:
            unknown += inside(ts)
            continue
        new = shas(text) - per[pr]["seen"]
        per[pr]["seen"] |= new
        again = resumed is None or re.search(r"re-?(review|check)|fixes for your", opening(text), re.I)
        per[pr]["review_rounds"] += bool(inside(ts) and (new or (again and not shas(text))))
    sessions, unparsed = collections.defaultdict(list), 0
    for key, s in at.sends.items():
        head = s["text"].split("\n")[0]
        if not head.startswith("PR ready") or role_of(s["title"]) != "agent" or not inside(s["ts"]):
            continue
        pr = first(head)
        if not pr:  # no PR number: counted in `data`, no distinct PR
            unparsed += 1
            continue
        sessions[s["file"].session].append(pr)
        found = re.findall(r"head\W+(?:SHA\W+)?([0-9a-f]{7})", s["text"]) or sorted(shas(head)) or sorted(shas(s["text"]))[:1]
        per[pr]["ready"].add(found[0] if found else key)
    return per, sessions, unknown, unparsed


def report(a):
    since, until = when(a.since), when(a.until)
    if since is None or until is None or since >= until:
        die("--since and --until must be UTC times like 2026-01-31T00:00:00Z, in order", 2)
    paths = set()
    for t in a.target:
        if not os.path.exists(t):
            die(f"no such file or folder: {t}", 2)
        folder = t[:-6] if t.endswith(".jsonl") else t
        found = ([t] if t.endswith(".jsonl") else []) + glob.glob(os.path.join(glob.escape(folder), "**/*.jsonl"), recursive=True)
        if not found:
            print(f"warning: no transcripts in {t}", file=sys.stderr)
        paths |= set(found)
    if not paths:
        die("no transcripts found", 2)
    prs, repo = load_prs(a.prs, a.generated)
    files = [Transcript(p) for p in sorted(paths)]
    at = Attribution(files, prs, repo)
    inside = lambda ts: bool(ts) and since <= ts < until
    owner, copies = originals(files, "calls")
    outside = timeless = 0
    sessions, issues, na, unpriced, total, groups, partial = {}, {}, {}, collections.Counter(), 0.0, {}, set()
    for f, c in owner.values():
        role, issue, why = at.sub(f) if f.sub else at.main(c)
        if not inside(c["ts"]):
            partial.add(issue)
            timeless += not c["ts"]
            outside += bool(c["ts"])
            continue
        c["cost"] = cost_of(c)
        free = c["cost"] is None
        if free:
            unpriced[c["model"]] += 1
            c["cost"] = 0.0
        total += c["cost"]
        reviewer = f.sub and "reviewer" in str(f.meta.get("agentType"))
        sid = f.session[:8] + (f"/{f.agent[:8]}" if f.sub else "")
        s = sessions.setdefault(sid, {"id": sid, "role": role, "kind": "reviewer" if reviewer else "subagent" if f.sub else "main",
                                      "issues": set(), "max_context": 0, "runs": {}, "calls": 0, "cost": 0.0, "over": 0.0})
        s["role"] = role if s["role"] == "other" else s["role"]  # named after its first calls
        s["max_context"] = max(s["max_context"], c["ctx"])
        s["issues"] |= {issue} - {None}
        add({0: s}, 0, c)
        add(s["runs"], f"{c['model']}/{c['effort']}", c)
        add(groups, f"{role}/{s['kind']}", c)
        if issue:
            e = issues.setdefault(issue, {"issue": issue, "sessions": set(), "runs": {}, "reviewer_cost": 0.0, "unpriced_calls": 0,
                                           "calls": 0, "cost": 0.0, "over": 0.0})
            e["sessions"] |= set() if f.sub else {sid}
            e["unpriced_calls"] += free
            e["reviewer_cost"] += c["cost"] if reviewer else 0
            add(e["runs"], f"{c['model']}/{c['effort']}", c)
            add({0: e}, 0, c)
        else:
            add(na, (sid, why), c)
    per, ready, unknown, unparsed = rounds(at, inside)
    merged = [p for p in prs.values() if p["merged_at"] and inside(p["merged_at"])]
    rows = [{"pr": p["pr"], "issues": sorted(p["refs"]), "type": p["type"], "hand_lines": p["hand"], "generated_lines": p["generated"],
             "excluded": p["excluded"], "review_rounds": per[p["pr"]]["review_rounds"] if p["pr"] in per else 0,
             "ready_heads": len(per[p["pr"]]["ready"]) if p["pr"] in per else 0} for p in sorted(merged, key=lambda p: p["pr"])]
    for n, e in issues.items():
        mine = [p for p in merged if n in p["refs"] and not p["excluded"]]
        kinds = "fix" if mine and all(p["type"] == "fix" for p in mine) else "feature"
        e.update(prs=sorted(p["pr"] for p in mine), hand_lines=sum(p["hand"] for p in mine), partial=n in partial,
                 kind=f"{kinds}/{size_class(sum(p['hand'] for p in mine))}" if mine else "no PR merged in window")
    work = [r for r in rows if not r["excluded"]]
    agent = [g for k, g in groups.items() if k.startswith("agent/")]
    ratio = lambda x, y: round(x / y, 4) if y else None
    med = lambda xs: statistics.median(xs) if xs else None
    runs = lambda role: {k: sum(1 for s in sessions.values() if s["role"] == role and s["kind"] == "main" and k in s["runs"])
                         for k in sorted({k for s in sessions.values() for k in s["runs"]})}
    out = {"window": [a.since, a.until],
           "data": {"files": len(files), "calls": sum(s["calls"] for s in sessions.values()), "copied_calls_dropped": copies,
                    "calls_outside_window": outside, "calls_without_time": timeless,
                    "calls_without_usage": sum(len(f.no_usage) for f in files), "synthetic": sum(len(f.synthetic) for f in files), "ready_without_pr": unparsed,
                    "unreadable_lines": sum(f.bad for f in files), "unpriced_calls": dict(unpriced)},
           "summary": {"cost": total, "cost_on_issues": sum(e["cost"] for e in issues.values()),
                       "cost_not_attributable": sum(e["cost"] for e in na.values()), "by_role": groups,
                       "agent_over_250k_share": ratio(sum(g["over"] for g in agent), sum(g["cost"] for g in agent)),
                       "agent_main_over_250k_share": ratio(groups.get("agent/main", {}).get("over", 0), groups.get("agent/main", {}).get("cost", 0)),
                       "agent_sessions": sum(1 for s in sessions.values() if s["role"] == "agent" and s["kind"] == "main"),
                       "agent_sessions_by_run": runs("agent"), "coordinator_sessions_by_run": runs("coordinator"),
                       "sessions_2plus_ready": sum(len(v) > 1 for v in ready.values()),
                       "sessions_2plus_ready_same_pr": sum(max(collections.Counter(v).values()) > 1 for v in ready.values()),
                       "sessions_2plus_prs": sum(len(set(v)) > 1 for v in ready.values()), "sessions_any_ready": len(ready),
                       "prs_merged": len(work), "median_hand_lines": med([r["hand_lines"] for r in work]),
                       "median_all_lines": med([r["hand_lines"] + r["generated_lines"] for r in work]),
                       "reviews_of_unknown_pr": unknown, "reviewed_prs": sum(r["review_rounds"] > 0 for r in work),
                       "mean_rounds_reviewed": ratio(sum(r["review_rounds"] for r in work), sum(r["review_rounds"] > 0 for r in work)),
                       "median_issue_cost_complete": med([e["cost"] for e in issues.values() if e["prs"] and not e["partial"] and not e["unpriced_calls"]])},
           "issues": [issues[n] for n in sorted(issues)], "prs": rows,
           "sessions": sorted(sessions.values(), key=lambda s: -s["cost"]),
           "not_attributable": [{"id": k[0], "reason": k[1], **e} for k, e in sorted(na.items(), key=lambda x: -x[1]["cost"])]}

    def clean(o):
        if isinstance(o, dict):
            return {k: clean(v) for k, v in o.items()}
        if isinstance(o, (list, set)):
            return [clean(x) for x in (sorted(o) if isinstance(o, set) else o)]
        return round(o, 4) if isinstance(o, float) else o
    out = clean(out)
    if a.json:
        print(json.dumps(out, indent=1))
        return
    runs_of = lambda e: ", ".join(f"{k} ({v['calls']})" for k, v in e["runs"].items())
    for part in ("data", "summary"):
        print(f"## {part}  {' .. '.join(out['window'])}")
        for k, v in out[part].items():
            print(f"- {k}: {json.dumps(v)}")
    print("\n| issue | kind | cost | over 250k | reviewer | sessions | PRs | hand lines | not comparable |\n|---|---|---|---|---|---|---|---|---|")
    for e in out["issues"]:
        print(f"| #{e['issue']} | {e['kind']} | {e['cost']:.2f} | {100 * e['over'] / (e['cost'] or 1):.0f}% | {e['reviewer_cost']:.2f} | "
              f"{len(e['sessions'])} | {' '.join(map(str, e['prs']))} | {e['hand_lines']} | {'partial ' * e['partial']}{'unpriced' * (e['unpriced_calls'] > 0)} |")
    print("\n| PR | hand lines | generated | review rounds | ready heads |\n|---|---|---|---|---|")
    for r in out["prs"]:
        if not r["excluded"]:
            print(f"| {r['pr']} | {r['hand_lines']} | {r['generated_lines']} | {r['review_rounds']} | {r['ready_heads']} |")
    print("\n| session | role | issues | model/effort (calls) | max context | cost |\n|---|---|---|---|---|---|")
    for e in out["sessions"]:
        if e["kind"] == "main":
            print(f"| {e['id']} | {e['role']} | {' '.join(map(str, e['issues']))} | "
                  f"{runs_of(e)} | {e['max_context']} | {e['cost']:.2f} |")
    print("\nNot attributable:")
    for e in out["not_attributable"]:
        print(f"- {e['id']}: {e['cost']:.2f}, {e['reason']}")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sp = ap.add_subparsers(dest="cmd", required=True)
    f = sp.add_parser("fetch")
    f.add_argument("repo")
    f.add_argument("--since", required=True)
    f.add_argument("--out", required=True)
    r = sp.add_parser("report")
    r.add_argument("target", nargs="+")
    r.add_argument("--since", required=True)
    r.add_argument("--until", required=True)
    r.add_argument("--prs")
    r.add_argument("--generated")
    r.add_argument("--json", action="store_true")
    a = ap.parse_args()
    (fetch if a.cmd == "fetch" else report)(a)


if __name__ == "__main__":
    main()
