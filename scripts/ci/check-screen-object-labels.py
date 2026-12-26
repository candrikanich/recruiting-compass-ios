#!/usr/bin/env python3
"""Fail when a UI-test screen object looks up a label or identifier the app no longer contains.

Screen objects copy accessibility strings from the app by hand, so a copy change leaves
selectors stale and the first sign is a red nightly (#846). PR CI can't run the E2E suite,
so this checks the quoted literals statically instead.

The allowlist (screen-object-label-allowlist.txt, one "File.swift: literal" per line) is a
baseline of literals that are not found verbatim today (stale, or built at runtime). It is a
ratchet: new drift fails, and an entry that starts matching the app fails until it is removed.

Usage: check-screen-object-labels.py [--app DIR] [--screens DIR] [--allowlist FILE]
Exit 0 = clean, 1 = problems listed on stderr.
"""
import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
XCODE = ROOT / "TheRecruitingCompass"

# Literals a screen object uses to find an element: element["x"], and 'x' / .contains("x") /
# .hasPrefix("x") operands that match on label/identifier/title, plus string arguments to any helper in the
# UI-test Helpers that forwards that parameter into an element query (see forwarding_helpers).
STR = r'"((?:[^"\\]|\\.)*)"'
SUBSCRIPT = re.compile(r"\[" + STR + r"\]")
PREDICATE = re.compile(r"(?:label|identifier|title|value)\s+(?:CONTAINS|BEGINSWITH|ENDSWITH|==)(?:\[c\])?\s+'([^']*)'")
FRAGMENT_CALLS = (
    re.compile(r"\blabel\.(?:contains|hasPrefix|hasSuffix)\(" + STR),
    re.compile(r"matching\(identifier:\s*" + STR),
)
# Suffix FormFieldWrapper appends to the label of a field created with isRequired: true. A
# selector ending in it matches only that composed label, never a same-named plain string.
REQUIRED_SUFFIX = ", required"


def strip_comments(source: str) -> str:
    """Drop // and /* */ comments, leaving string literals (and the URLs in them) intact."""
    out, i, n = [], 0, len(source)
    while i < n:
        two = source[i : i + 2]
        if source[i] == '"':
            j = i + 1
            while j < n and source[j] != '"':
                j += 2 if source[j] == "\\" else 1
            out.append(source[i : j + 1])
            i = j + 1
        elif two == "//":
            while i < n and source[i] != "\n":
                i += 1
        elif two == "/*":
            end = source.find("*/", i + 2)
            i = n if end < 0 else end + 2
        else:
            out.append(source[i])
            i += 1
    return "".join(out)


def function_bodies(source: str):
    """Yield (name, first String parameter, body) for each func whose first parameter is a String."""
    for match in re.finditer(r"func\s+(\w+)\s*\(([^)]*)\)[^{]*\{", source):
        first = re.match(r"\s*(?:\w+\s+)?(\w+)\s*:\s*String\b", match.group(2))
        if not first:
            continue
        depth, j = 1, match.end()
        while j < len(source) and depth:
            depth += {"{": 1, "}": -1}.get(source[j], 0)
            j += 1
        yield match.group(1), first.group(1), source[match.end() : j]


def forwarding_helpers(helper_sources):
    """Map helper name -> exact, for helpers that pass their first String parameter into an
    element query (subscript or predicate argument), directly or via another such helper."""
    funcs = [f for src in helper_sources for f in function_bodies(src)]
    found = {}
    changed = True
    while changed:
        changed = False
        for name, param, body in funcs:
            if name in found:
                continue
            p = re.escape(param)
            if re.search(r"\[" + p + r"\]", body):
                found[name] = True
            elif re.search(r"format:[\s\S]*?,\s*" + p + r"\b", body):
                found[name] = False
            else:
                via = [h for h in found if re.search(r"\b" + h + r"\(\s*(?:\w+:\s*)?" + p + r"\b", body)]
                if not via:
                    continue
                found[name] = found[via[0]]
            changed = True
    return found


def selector_literals(source: str, helpers):
    """Yield (line, literal, exact): exact literals must be a whole string in the app, fragment
    operands (CONTAINS and friends) only part of one."""
    patterns = [(SUBSCRIPT, True), (PREDICATE, False)] + [(pat, False) for pat in FRAGMENT_CALLS]
    for name, exact in helpers.items():
        patterns.append((re.compile(r"\b" + name + r"\(\s*(?:\w+:\s*)?" + STR), exact))
    for lineno, line in enumerate(strip_comments(source).splitlines(), 1):
        if line.lstrip().startswith("func "):
            continue
        for pattern, exact in patterns:
            for match in pattern.finditer(line):
                literal = match.group(1)
                if "\\(" in literal or "[" in literal or not re.search(r"[A-Za-z]", literal):
                    continue  # interpolated, regex or symbol-only: nothing static to compare
                yield lineno, literal, exact


def string_literals(source: str):
    """Yield the static text of every string literal in comment-free Swift source, including
    literals nested in interpolations. The `\\(...)` code of an interpolation is not text."""
    n = len(source)

    def string(i: int) -> int:
        buf = []
        while i < n and source[i] != '"':
            if source.startswith("\\(", i):
                yield "".join(buf)
                buf = []
                i = yield from interpolation(i + 2)
            elif source[i] == "\\":
                buf.append(source[i : i + 2])
                i += 2
            else:
                buf.append(source[i])
                i += 1
        yield "".join(buf)
        return i + 1

    def interpolation(i: int) -> int:
        depth = 1
        while i < n and depth:
            if source[i] == '"':
                i = yield from string(i + 1)
                continue
            depth += {"(": 1, ")": -1}.get(source[i], 0)
            i += 1
        return i

    i = 0
    while i < n:
        i = (yield from string(i + 1)) if source[i] == '"' else i + 1


def call_arguments(source: str, start: int) -> str:
    """Argument text of the call whose "(" is at start, up to its balancing ")", skipping strings."""
    depth, i, n = 0, start, len(source)
    while i < n:
        ch = source[i]
        if ch == '"':
            i += 1
            while i < n and source[i] != '"':
                i += 2 if source[i] == "\\" else 1
        elif ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
            if not depth:
                return source[start + 1 : i]
        i += 1
    return source[start + 1 :]


def required_field_labels(app_dir: Path) -> set:
    """Static `label:` of every FormFieldWrapper(... isRequired: true ...) call in the app."""
    labels = set()
    for file in sorted(app_dir.rglob("*.swift")):
        source = strip_comments(file.read_text(errors="ignore"))
        for call in re.finditer(r"\bFormFieldWrapper\s*\(", source):
            args = call_arguments(source, call.end() - 1)
            label = re.search(r"\blabel:\s*" + STR, args)
            if label and "\\(" not in label.group(1) and re.search(r"\bisRequired:\s*true\b", args):
                labels.add(label.group(1))
    return labels


def app_corpus(app_dir: Path) -> str:
    """Text a label can come from: Swift string literals (each wrapped in quotes, so an exact
    selector matches a whole literal) and the raw string catalogs. Swift code is left out, so
    an identifier like `hasUnread` cannot stand in for the label "Unread"."""
    parts = []
    for file in sorted(app_dir.rglob("*")):
        if file.suffix == ".swift":
            literals = string_literals(strip_comments(file.read_text(errors="ignore")))
            parts.extend(f'"{text}"' for text in literals)
        elif file.suffix in (".xcstrings", ".strings"):
            parts.append(file.read_text(errors="ignore"))
    return "\n".join(parts)


def is_in_app(literal: str, exact: bool, corpus: str, required_labels: set) -> bool:
    if (f'"{literal}"' if exact else literal) in corpus:
        return True
    if not literal.endswith(REQUIRED_SUFFIX):
        return False
    title = literal[: -len(REQUIRED_SUFFIX)]
    return bool(title) and any(title == label if exact else title in label for label in required_labels)


def load_allowlist(path: Path):
    if not path.exists():
        return set()
    return {
        line.strip()
        for line in path.read_text().splitlines()
        if line.strip() and not line.lstrip().startswith("#")
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--app", type=Path, default=XCODE / "TheRecruitingCompass")
    parser.add_argument("--screens", type=Path, default=XCODE / "TheRecruitingCompassUITests" / "Helpers")
    parser.add_argument("--allowlist", type=Path, default=Path(__file__).with_name("screen-object-label-allowlist.txt"))
    args = parser.parse_args()

    corpus = app_corpus(args.app)
    required_labels = required_field_labels(args.app)
    allowed = load_allowlist(args.allowlist)
    helpers = forwarding_helpers(strip_comments(f.read_text()) for f in sorted(args.screens.glob("*.swift")))
    stale, redundant, seen = [], [], set()
    for screen in sorted(args.screens.glob("*ScreenObject.swift")):
        for lineno, literal, exact in selector_literals(screen.read_text(), helpers):
            key = f"{screen.name}: {literal}"
            found = is_in_app(literal, exact, corpus, required_labels)
            if key in allowed:
                seen.add(key)
                if found:
                    redundant.append(f"{key} (now matches the app; remove from the allowlist)")
            elif not found:
                stale.append(f"{screen.name}:{lineno}: \"{literal}\"")
    redundant += [f"{key} (no longer used by the screen object; remove from the allowlist)"
                  for key in sorted(allowed - seen)]

    if stale:
        print("Screen objects reference labels the app no longer contains:", file=sys.stderr)
        print("\n".join(stale), file=sys.stderr)
        print("Update the screen object to the app's current copy.", file=sys.stderr)
    if redundant:
        print("Allowlist entries to remove:", file=sys.stderr)
        print("\n".join(redundant), file=sys.stderr)
    if stale or redundant:
        return 1
    print("check-screen-object-labels: every screen-object label exists in the app")
    return 0


if __name__ == "__main__":
    sys.exit(main())
