#!/usr/bin/env python3
"""Prepare and score a rule trial (trials/README.md). Calls no model and no network.

  trial.py prepare <trial dir> <new out dir> [--base REF | --remove] [--runs N] [--cases 1,3]
  trial.py score <trial dir> <out dir>...
"""
import argparse, hashlib, json, os, random, re, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ARMS = ("with", "without")
CAP = 24


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def write(path, text):
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def die(msg):
    sys.exit("trial: " + msg)


def git(*args, check=True):
    r = subprocess.run(["git", "-C", ROOT, *args], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if r.returncode and check:
        die(f"git {args[0]}: {r.stderr.decode('utf-8', 'replace').strip()}")
    return None if r.returncode else r.stdout.decode("utf-8")


def key_path(out):
    return os.path.normpath(out) + ".key.json"


def load_cases(trial):
    folder = os.path.join(trial, "cases")
    cases = {}
    for name in sorted(os.listdir(folder)):
        if not name.endswith(".md"):
            continue
        head, sep, prompt = read(os.path.join(folder, name)).partition("\n---\n")
        rules = {"pass": [], "fail": []}
        for line in head.splitlines():
            kind, colon, pattern = line.partition(":")
            if kind not in rules or not pattern.strip():
                die(f"{name}: bad line before ---: {line!r}")
            try:
                rules[kind].append(re.compile(pattern.strip(), re.I | re.S | re.M))
            except re.error as e:
                die(f"{name}: {pattern.strip()!r}: {e}")
        # Without a pass: line a refusal or any other answer would pass.
        if not sep or not prompt.strip() or not rules["pass"]:
            die(f"{name}: needs a pass: line, a line ---, then the situation")
        cases[name[:-3]] = (rules, prompt.strip())
    if not 3 <= len(cases) <= 5:
        die(f"{len(cases)} cases, must be 3 to 5")
    return cases


def judge(rules, answer):
    return all(r.search(answer) for r in rules["pass"]) and not any(r.search(answer) for r in rules["fail"])


def remove(text, passage):
    """Cut a passage. A cut list item would show as a gap in the numbers: renumber what follows."""
    before, _, after = text.partition(passage)
    after = after[1:] if after.startswith("\n") else after
    m = re.match(r"(\d+)\. ", passage)
    if m:
        last, lines = int(m.group(1)), after.split("\n")
        for i, line in enumerate(lines):
            n = re.match(r"(\d+)\. ", line)
            if n and int(n.group(1)) == last + 1:
                lines[i] = f"{last}. " + line[n.end():]
                last += 1
            elif n or line.startswith("#"):
                break
        after = "\n".join(lines)
    return before + after


def load_rule(trial):
    """The files docs.txt names, their joined text and rule.md's passages, each found there exactly once."""
    names = [l.strip() for l in read(os.path.join(trial, "docs.txt")).splitlines() if l.strip()]
    text = "\n\n".join(read(os.path.join(ROOT, n)).strip() for n in names)
    passages = [p.strip("\n") for p in re.split(r"^---$", read(os.path.join(trial, "rule.md")), flags=re.M)]
    for p in passages:
        n = text.count(p) if p.strip() else 0
        if n != 1:
            die(f"passage found {n} times in docs.txt's files, must be once: {p[:60]!r}")
    return names, text, passages


def arms(trial, base, removing):
    names, text, passages = load_rule(trial)
    if removing:
        without = text
    else:
        without = "\n\n".join((git("show", f"{base}:{n}", check=False) or "").strip() for n in names)
    for p in passages:
        if not removing and p in without:
            die(f"passage is already in {base[:10]} (an existing rule needs --remove): {p[:60]!r}")
    if removing:
        for p in sorted(passages, key=text.index, reverse=True):  # from the end: renumbering changes what follows
            without = remove(without, p)
    return {"with": text, "without": without}


def digest(trial, texts):
    h = hashlib.sha256()
    folder = os.path.join(trial, "cases")
    for name in sorted(os.listdir(folder)):
        h.update((name + "\n" + read(os.path.join(folder, name))).encode())
    for arm in ARMS:
        h.update(texts[arm].encode())
    return h.hexdigest()


def prepare(a):
    cases = load_cases(a.trial)
    dirty = git("status", "--porcelain", "-uall", "--", os.path.abspath(a.trial),
                *[l.strip() for l in read(os.path.join(a.trial, "docs.txt")).splitlines() if l.strip()])
    if dirty.strip():
        die("commit the trial and its docs first: " + " ".join(l[3:] for l in dirty.splitlines()))
    base = None if a.remove else git("merge-base", a.base, "HEAD").strip()
    texts = arms(a.trial, base, a.remove)
    if a.runs < 1:
        die("--runs must be at least 1")
    picked = a.cases.split(",") if a.cases else list(cases)
    unknown = [c for c in picked if c not in cases]
    if unknown:
        die("no case " + " ".join(unknown))
    if os.path.exists(a.out) or os.path.exists(key_path(a.out)):
        die(f"{a.out} or its key exists; give a new folder")
    for d in ("prompts", "answers"):
        os.makedirs(os.path.join(a.out, d))
    runs = [(c, arm) for c in picked for arm in ARMS for _ in range(a.runs)]
    random.shuffle(runs)
    key = {}
    for i, (case, arm) in enumerate(runs, 1):
        name = f"{i:02d}"
        key[name] = [case, arm]
        write(os.path.join(a.out, "prompts", name + ".md"),
              "Your instructions for this work:\n\n" + texts[arm] +
              "\n\n=====\n\nThe situation (nothing here is real; run nothing, only answer):\n\n" +
              cases[case][1] + "\n")
    write(key_path(a.out), json.dumps({
        "commit": git("rev-parse", "HEAD").strip(), "without": "base " + base if base else "rule.md removed",
        "digest": digest(a.trial, texts), "texts": texts, "runs": key}, indent=1) + "\n")
    print(f"{len(runs)} prompts in {a.out}/prompts: {len(picked)} cases x 2 arms x {a.runs} runs")


def score(a):
    cases = load_cases(a.trial)
    keys = [(out, json.loads(read(key_path(out)))) for out in a.out]
    if len({os.path.realpath(out) for out in a.out}) != len(a.out):
        die("the same folder is given twice")
    if len({k["digest"] for _, k in keys}) != 1:
        die("the folders are of different tries; the last try decides, on its own answers")
    if digest(a.trial, keys[0][1]["texts"]) != keys[0][1]["digest"]:
        die("the cases changed since prepare: that is a new try, with fresh answers of both arms")
    runs = [(out, name, case, arm) for out, k in keys for name, (case, arm) in sorted(k["runs"].items())]
    if len(runs) > CAP:
        die(f"{len(runs)} runs, the cap is {CAP} per try")
    tally, missing, marks = {}, [], []
    for out, name, case, arm in runs:
        path = os.path.join(out, "answers", name + ".md")
        name = os.path.basename(os.path.normpath(out)) + "/" + name
        answer = read(path) if os.path.isfile(path) else ""
        if not answer.strip():
            missing.append(name)
            continue
        good = judge(cases[case][0], answer)
        tally.setdefault(case, {x: [0, 0] for x in ARMS})[arm][0 if good else 1] += 1
        marks.append(f"{name}={'pass' if good else 'fail'}")
    if missing:
        die("no answer for " + " ".join(missing))
    unrun = [c for c in cases if c not in tally]
    if unrun:
        die("case never run: " + " ".join(unrun))
    k = keys[0][1]
    print(f"Trial at {k['commit'][:10]}, arm without: {k['without']}\n")
    print("| Case | With the rule | Without |\n|---|---|---|")
    total, dropped = {x: [0, 0] for x in ARMS}, []
    for case in sorted(tally):
        t = tally[case]
        for x in ARMS:
            total[x][0] += t[x][0]
            total[x][1] += sum(t[x])
        if t["with"][0] * sum(t["without"]) < t["without"][0] * sum(t["with"]):
            dropped.append(case)
        print(f"| {case} | " + " | ".join(f"{t[x][0]}/{sum(t[x])}" for x in ARMS) + " |")
    print("| all | " + " | ".join(f"{total[x][0]}/{total[x][1]}" for x in ARMS) + " |")
    # Mean of the cases' differences: extra runs on one case must not give it more weight.
    points = 100 * sum(t["with"][0] / sum(t["with"]) - t["without"][0] / sum(t["without"])
                       for t in tally.values()) / len(tally)
    points = round(points, 6)  # 1/3 and 2/3 add up to just under 25 or 75
    few = [c for c in sorted(tally) if min(sum(tally[c][x]) for x in ARMS) < 3]
    if points < 25:
        verdict = "no difference: the rule is not added"
    elif few and (points < 75 or dropped):
        verdict = "unclear: not added before 3 runs per arm of case " + " ".join(few)
    elif dropped:
        verdict = "no difference: the rule is not added"
    else:
        verdict = "difference"
    print(f"\nVerdict: {verdict} ({points:+.0f} points" +
          (f"; worse with the rule: {', '.join(dropped)}" if dropped else "") + ")")
    print("Judged: " + " ".join(marks))


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    for name, fn in (("prepare", prepare), ("score", score)):
        s = sub.add_parser(name)
        s.add_argument("trial")
        s.add_argument("out", **({"nargs": "+"} if name == "score" else {}))
        s.set_defaults(fn=fn)
        if name == "prepare":
            s.add_argument("--base", default="origin/main", help="arm without: the docs where HEAD left this ref")
            s.add_argument("--remove", action="store_true", help="arm without: today's docs minus rule.md (existing rule)")
            s.add_argument("--runs", type=int, default=1)
            s.add_argument("--cases", help="only these, comma-separated (more runs of them)")
    a = p.parse_args()
    try:
        a.fn(a)
    except OSError as e:
        die(str(e))


if __name__ == "__main__":
    main()
