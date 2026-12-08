#!/usr/bin/env bash
# Check the agent instruction files of unit checkouts. Warnings only: it edits nothing.
# Usage: agents-lint.sh [--ledger <ledger-dir>] [<unit-dir>...]     (default: current directory)
#
# Warns, per unit folder, when:
#   - AGENTS.md is missing, or longer than MAX_CHARS characters (default 12000)
#   - there is no CLAUDE.md (or .claude/CLAUDE.md), or neither imports AGENTS.md
#     (an @path line outside code, or CLAUDE.md being a link to AGENTS.md)
#   - a line of those files contradicts a kit flow rule: wait-ci, report-after-ci,
#     self-merge, direct-push. A negated line ("never wait for CI") is not reported.
# Generated blocks (<!-- BEGIN:name --> ... <!-- END:name -->, or <!-- name:start --> ...
# <!-- name:end -->) are listed with their size, and findings inside one name it: fix those in
# the tool that writes the block.
#
# Per project, <ledger-dir>/.agents-lint (KEY=VALUE lines, # comments):
#   MAX_CHARS=20000
#   DROP=<rule>                 turn a rule's built-in patterns off
#   PATTERN=<rule>: <regex>     add a pattern (case ignored) to a rule, or a new rule
# Exit 0, warnings or not; 2 on a usage error or a folder that is not there.
set -euo pipefail

command -v python3 >/dev/null 2>&1 || { echo "agents-lint.sh needs python3" >&2; exit 2; }

python3 -I - "$@" <<'PY'
import os, re, sys

def usage(msg):
    sys.stderr.write(f"agents-lint.sh: {msg}\n")
    sys.exit(2)

args, ledger, units = sys.argv[1:], None, []
while args:
    a = args.pop(0)
    if a == "--ledger":
        if not args or not os.path.isdir(args[0]):
            usage("--ledger needs an existing folder")
        ledger = args.pop(0)
    elif a.startswith("-"):
        usage(f"unknown option {a}")
    else:
        units.append(a)

CI = r"(?:the\s+|all\s+|your\s+)?(?:pr(?:'s)?\s+)?(?:ci\b|checks\b|github actions\b)"
GREEN = r"\b(?:ci|checks)\s+(?:is\s+|are\s+|goes\s+|turns\s+|has\s+|have\s+)?(?:green|pass(?:es|ed)?)\b"
RULES = {  # id: (what the kit says, patterns)
    "wait-ci": ("agents never wait for CI",
                [r"\b(?:wait(?:s|ing)?|poll(?:s|ing)?)\s+(?:(?:for|on|until|till)\s+)?" + CI,
                 r"\bgh pr checks\b[^.;]*--watch", r"\bgh run watch\b"]),
    "report-after-ci": ('"PR ready" goes out on push, not on green CI',
                        [r"\b(?:report(?:s|ing)?|pr ready)\b[^.;]{0,60}?\b(?:after|once|when|until|only if)\b[^.;]{0,30}?" + GREEN,
                         r"\b(?:ci|checks)\s+(?:must|should|has to|have to)\s+(?:be green|pass)\s+before\s+(?:you\s+)?(?:report|pr ready)"]),
    "self-merge": ("an agent never merges its own PR",
                   [r"\bmerg(?:e|ing)\s+(?:your|its|their)\s+(?:own\s+)?(?:pr|pull request)s?\b",
                    r"\bmerge\s+(?:the|this)\s+(?:pr|pull request)\s+(?:yourself|once|when|after)\b",
                    r"\bgh pr merge\b", r"\bself-merg\w+"]),
    "direct-push": ("one branch and one PR per issue",
                    [r"\b(?:push(?:es|ing)?|commit(?:s|ting)?)\s+(?:directly|straight)\s+(?:to|on|into)\s+(?:the\s+)?(?:main|master|develop)\b",
                     r"\bgit push (?:-u )?origin (?:main|master|develop)\b"]),
}

unreadable = []  # files that are there but cannot be opened, in the order met

def read(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            return fh.read()
    except OSError:
        if path not in unreadable:
            unreadable.append(path)
        return None

max_chars, patterns, config_notes = 12000, {k: list(v[1]) for k, v in RULES.items()}, []
config = os.path.join(ledger, ".agents-lint") if ledger else None
if config and os.path.isfile(config):
    drops, adds = [], []
    for n, line in enumerate((read(config) or "").split("\n"), 1):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        key, _, val = (p.strip() for p in line.partition("="))
        rule, _, rx = (p.strip() for p in val.partition(":"))
        if key == "MAX_CHARS" and val.isdecimal():
            max_chars = int(val)
        elif key == "DROP" and val in RULES:
            drops.append(val)
        elif key == "PATTERN" and rule and rx:
            try:
                re.compile(rx)
                adds.append((rule, rx))
            except re.error as e:
                config_notes.append(f".agents-lint:{n}: bad pattern ({e})")
        else:
            config_notes.append(f".agents-lint:{n}: not understood: {line}")
    for rule in drops:
        patterns[rule] = []
    for rule, rx in adds:
        patterns.setdefault(rule, []).append(rx)

NEGATION = re.compile(r"\b(?:never|not|no|nor|cannot|without|instead of|forbid\w*|block\w*|refus\w*)\b|n't\b", re.I)
ACTOR = re.compile(r"\b(?:coordinator|owner|maintainer)\b", re.I)
DENIED_AFTER = re.compile(r"[^.;,]{0,30}?\b(?:is|are)\s+(?:not\b|never\b|forbidden|blocked)", re.I)
FENCE = re.compile(r"\s*(?:```|~~~)")

def blocks_of(lines):
    """Generated blocks as (name, first, last) line numbers; only closed pairs count."""
    mark = re.compile(r"\s*<!--\s*(?:(begin|start|end)\s*[: ]\s*(.+?)|(.+?)\s*[: ]\s*(begin|start|end))\s*-->\s*$", re.I)
    found, opened, fenced = [], [], False
    for i, line in enumerate(lines, 1):
        if FENCE.match(line):
            fenced = not fenced
        m = None if fenced else mark.match(line)
        if not m:
            continue
        kind = (m.group(1) or m.group(4)).lower()
        name = (m.group(2) or m.group(3)).strip()
        if kind != "end":
            opened.append((name, i))
            continue
        for k in range(len(opened) - 1, -1, -1):
            if opened[k][0].lower() == name.lower():
                found.append((opened[k][0], opened[k][1], i))
                del opened[k:]
                break
    outer = []  # a block inside another one is part of it
    for b in sorted(found, key=lambda b: b[1]):
        if not outer or b[1] > outer[-1][2]:
            outer.append(b)
    return outer

def paragraphs(lines):
    """Hard-wrapped lines joined, as (text, [(offset, line number)])."""
    text, marks, fenced = "", [], False
    for i, line in enumerate(lines, 1):
        fence = bool(FENCE.match(line))
        clean = line.replace("`", "").replace("**", "").strip()
        alone = fence or fenced or not clean or clean.startswith(("#", "|", "<!--"))
        if text and (alone or re.match(r"(?:[-*+]|\d+[.)])\s", clean)):
            yield text, marks
            text, marks = "", []
        if fence:
            fenced = not fenced
            continue
        if not clean:
            continue
        marks.append((len(text) + (1 if text else 0), i))
        text += (" " if text else "") + clean
        if alone:
            yield text, marks
            text, marks = "", []
    if text:
        yield text, marks

def contradictions(lines):
    for text, marks in paragraphs(lines):
        seen = set()
        for rule, rxs in patterns.items():
            for rx in rxs:
                for m in re.finditer(rx, text, re.I):
                    line = [n for off, n in marks if off <= m.start()][-1]
                    before = re.split(r"[.;!?:,()]\s|\s[(—-]\s?|\bbut\b|\bthen\b", text[:m.start()])[-1]
                    near = " ".join(before.split()[-6:])
                    if NEGATION.search(near) or ACTOR.search(before) or DENIED_AFTER.match(text[m.end():]) \
                       or re.search(r"\b(?:never|not|without)\s+wait", m.group(0), re.I) or (rule, line) in seen:
                        continue
                    seen.add((rule, line))
                    yield line, rule, " ".join(m.group(0).split())

def imports(path, target, hops=4):
    """Whether this file pulls in the target file (Claude Code follows imports four hops deep)."""
    if os.path.realpath(path) == os.path.realpath(target):
        return True
    text = read(path)
    if text is None:
        return False
    text = re.sub(r"<!--.*?-->", " ", text, flags=re.S)
    text = re.sub(r"^[ \t]*(```|~~~).*?(^[ \t]*\1|\Z)", " ", text, flags=re.S | re.M)
    text = re.sub(r"`[^`\n]*`", " ", text)
    for ref in re.findall(r"(?<!\S)@(\S+)", text):
        full = os.path.join(os.path.dirname(path), os.path.expanduser(ref.rstrip(".,;:)")))
        if os.path.realpath(full) == os.path.realpath(target):
            return True
        if hops > 1 and os.path.isfile(full) and imports(full, target, hops - 1):
            return True
    return False

if unreadable:
    config_notes.append(".agents-lint: unreadable")
total, missing_dir = 0, False
for note in config_notes:
    print(f"warn: {note}")
    total += 1
for unit in units or ["."]:
    if not os.path.isdir(unit):
        print(f"agents-lint.sh: not a folder: {unit}", file=sys.stderr)
        missing_dir = True
        continue
    root = os.path.abspath(unit)
    print(f"== {os.path.basename(root)}")
    warnings = []
    del unreadable[:]
    agents = os.path.join(root, "AGENTS.md")
    claudes = [c for c in ("CLAUDE.md", os.path.join(".claude", "CLAUDE.md")) if os.path.isfile(os.path.join(root, c))]
    if not os.path.isfile(agents):
        warnings.append("AGENTS.md: missing")
    if not claudes:
        warnings.append("CLAUDE.md: missing (add one with the line @AGENTS.md)")
    elif os.path.isfile(agents) and not any(imports(os.path.join(root, c), agents) for c in claudes) \
         and not unreadable:  # what an unreadable file imports is unknown
        warnings.append(f"{claudes[0]}: does not import AGENTS.md (add the line @AGENTS.md)")
    done = set()
    for rel in ["AGENTS.md"] + claudes:
        path = os.path.join(root, rel)
        if not os.path.isfile(path) or os.path.realpath(path) in done:
            continue
        done.add(os.path.realpath(path))
        content = read(path)
        if content is None:
            continue
        lines = content.split("\n")
        generated = blocks_of(lines)
        sizes = [(name, len("\n".join(lines[a - 1:b])) + 1) for name, a, b in generated]
        for name, size in sizes:
            print(f"info: {rel}: generated block \"{name}\": {size} characters")
        if rel == "AGENTS.md" and len(content) > max_chars:
            gen = sum(s for _, s in sizes)
            warnings.append(f"{rel}: {len(content)} characters, budget {max_chars} "
                            f"(hand-written {max(len(content) - gen, 0)}, generated {gen})")
        for line, rule, words in contradictions(lines):
            inside = [name for name, a, b in generated if a <= line <= b]
            where = f" [generated: {inside[0]}]" if inside else ""
            says = RULES.get(rule, ("a project pattern",))[0]
            warnings.append(f"{rel}:{line}{where}: \"{words}\" contradicts {rule} ({says})")
    warnings += [f"{os.path.relpath(p, root)}: unreadable" for p in unreadable]
    for w in warnings:
        print(f"warn: {w}")
    total += len(warnings)
print(f"agents-lint: {total} warning(s)")
sys.exit(2 if missing_dir else 0)
PY
