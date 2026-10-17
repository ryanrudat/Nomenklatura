#!/usr/bin/env python3
r"""Setting lint: no real-world names and no Gregorian years in game text.

Fails on
  * a whole-word, case-sensitive hit from the denylist in any non-test Swift
    file under the app target, outside comments;
  * the Gregorian year pattern \b(1[89]|20)\d\d\b inside a string literal
    (a \u{2014} escape is not a year).
A line that carries the marker `setting-lint:allow` (in a trailing comment)
is exempt; use it for protocol strings such as an API version header.

Usage: python3 -I scripts/setting_lint.py [--list PATH] [--root PATH] [--summary]
Exit status 1 when there are hits.
"""
import argparse
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
DEFAULT_LIST = os.path.join(ROOT, "Nomenklatura", "Nomenklatura", "Resources", "setting_denylist.txt")
APP_SOURCES = os.path.join(ROOT, "Nomenklatura", "Nomenklatura")
YEAR = re.compile(r"(?<!\\u\{)(?<![0-9A-Fa-f])\b(1[89]|20)\d\d\b")
ALLOW_MARKER = "setting-lint:allow"
# A literal that is a bare lowercase identifier ("order_shuanggui", "shuanggui")
# is a code key, not game text.
CODE_KEY = re.compile(r'^"[a-z0-9_]+"$')
PENDING = os.path.join(HERE, "setting_pending.txt")


def load_terms(path):
    terms = []
    with open(path, encoding="utf-8") as f:
        for raw in f:
            line = raw.strip()
            if line and not line.startswith("#"):
                terms.append(line)
    return terms


def strip_comments(src):
    """Blank out // and /* */ comments, keeping line numbers. Strings are
    respected so a // inside a literal survives."""
    out = []
    i, n = 0, len(src)
    in_block = 0
    while i < n:
        c = src[i]
        if in_block:
            if src.startswith("/*", i):
                in_block += 1
                i += 2
                continue
            if src.startswith("*/", i):
                in_block -= 1
                i += 2
                continue
            out.append("\n" if c == "\n" else " ")
            i += 1
            continue
        if src.startswith("/*", i):
            in_block = 1
            i += 2
            continue
        if src.startswith("//", i):
            while i < n and src[i] != "\n":
                i += 1
            continue
        if src.startswith('"""', i):
            end = src.find('"""', i + 3)
            end = n if end < 0 else end + 3
            out.append(src[i:end])
            i = end
            continue
        if c == '"':
            j = i + 1
            while j < n and src[j] != '"' and src[j] != "\n":
                if src[j] == "\\":
                    j += 1
                j += 1
            out.append(src[i:j + 1])
            i = j + 1
            continue
        out.append(c)
        i += 1
    return "".join(out)


LITERAL = re.compile(r'"""[\s\S]*?"""|#"[\s\S]*?"#|"(?:[^"\\\n]|\\.)*"')


def string_literals(code):
    for m in LITERAL.finditer(code):
        yield m.start(), m.group(0)


def swift_files(root):
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if not d.startswith(".")]
        for name in filenames:
            if name.endswith(".swift"):
                yield os.path.join(dirpath, name)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--list", default=DEFAULT_LIST)
    ap.add_argument("--root", default=APP_SOURCES)
    ap.add_argument("--summary", action="store_true", help="print per-term counts instead of every hit")
    args = ap.parse_args()

    terms = load_terms(args.list)
    if not terms:
        print("no denylist terms loaded", file=sys.stderr)
        return 2
    alternation = "|".join(re.escape(t) for t in sorted(terms, key=len, reverse=True))
    # A \n or \t escape inside a literal is a boundary, so "\n\nKennedy" is a hit.
    pattern = re.compile(r"(?:(?<![A-Za-z0-9_'])|(?<=\\n)|(?<=\\t))(?:" + alternation + r")(?![A-Za-z0-9_])")

    hits = []
    for path in sorted(swift_files(args.root)):
        with open(path, encoding="utf-8") as f:
            src = f.read()
        code = strip_comments(src)
        rel = os.path.relpath(path, ROOT)
        raw_lines = src.split("\n")

        def allowed(line_no):
            # A line carrying the marker (usually in a trailing comment) is exempt.
            return ALLOW_MARKER in raw_lines[line_no - 1]

        keys = {(code.count("\n", 0, start) + 1) for start, lit in string_literals(code) if CODE_KEY.match(lit)}
        for m in pattern.finditer(code):
            line = code.count("\n", 0, m.start()) + 1
            if not allowed(line) and line not in keys:
                hits.append((rel, line, m.group(0)))
        for start, lit in string_literals(code):
            if CODE_KEY.match(lit):
                continue
            for y in YEAR.finditer(lit):
                line = code.count("\n", 0, start + y.start()) + 1
                if not allowed(line):
                    hits.append((rel, line, "year " + y.group(0)))

    # Hits listed in scripts/setting_pending.txt are owned by another lane and
    # are reported as pending instead of failing the lint.
    pending = set()
    if os.path.exists(PENDING):
        for line in load_terms(PENDING):
            pending.add(line)
    pending_hits = [h for h in hits if f"{h[0]}:{h[1]}: {h[2]}" in pending]
    hits = [h for h in hits if f"{h[0]}:{h[1]}: {h[2]}" not in pending]
    for rel, line, term in pending_hits:
        print(f"pending (engine-owned): {rel}:{line}: {term}")

    if args.summary:
        counts = {}
        for _, _, term in hits:
            counts[term] = counts.get(term, 0) + 1
        for term, n in sorted(counts.items(), key=lambda kv: -kv[1]):
            print(f"{n:5d}  {term}")
        files = {}
        for rel, _, _ in hits:
            files[rel] = files.get(rel, 0) + 1
        print("--- files")
        for rel, n in sorted(files.items(), key=lambda kv: -kv[1]):
            print(f"{n:5d}  {rel}")
    else:
        for rel, line, term in hits:
            print(f"{rel}:{line}: {term}")
    print(f"{len(hits)} hit(s)", file=sys.stderr)
    return 1 if hits else 0


if __name__ == "__main__":
    sys.exit(main())
