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

# Literals a screen object uses to find an element: element["x"], fieldInput("x"),
# and 'x' operands in NSPredicate format strings that match on label/identifier/title.
SUBSCRIPT = re.compile(r'\["((?:[^"\\]|\\.)*)"\]')
HELPER_CALL = re.compile(r'\b(?:fieldInput|button|text|element)\("((?:[^"\\]|\\.)*)"')
PREDICATE = re.compile(r"(?:label|identifier|title|value)\s+(?:CONTAINS|BEGINSWITH|ENDSWITH|==)(?:\[c\])?\s+'([^']*)'")
# Shared suffix FormFieldWrapper appends to a required field's title.
COMPOSED_SUFFIXES = (", required",)


def selector_literals(source: str):
    """Yield (line, literal, exact): exact literals must be a whole string in the app, predicate
    operands (CONTAINS and friends) only a fragment of one."""
    for lineno, line in enumerate(source.splitlines(), 1):
        if line.lstrip().startswith("//"):
            continue
        for pattern in (SUBSCRIPT, HELPER_CALL, PREDICATE):
            exact = pattern is not PREDICATE
            for match in pattern.finditer(line):
                literal = match.group(1)
                if "\\(" in literal or "[" in literal or not re.search(r"[A-Za-z]", literal):
                    continue  # interpolated, regex or symbol-only: nothing static to compare
                yield lineno, literal, exact


def app_corpus(app_dir: Path) -> str:
    parts = []
    for pattern in ("*.swift", "*.xcstrings", "*.strings"):
        parts.extend(p.read_text(errors="ignore") for p in app_dir.rglob(pattern))
    return "\n".join(parts)


def is_in_app(literal: str, exact: bool, corpus: str) -> bool:
    candidates = {literal}
    for suffix in COMPOSED_SUFFIXES:
        if literal.endswith(suffix):
            candidates.add(literal[: -len(suffix)])
    needle = (lambda c: f'"{c}"') if exact else (lambda c: c)
    return any(c and needle(c) in corpus for c in candidates)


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
    allowed = load_allowlist(args.allowlist)
    stale, redundant, seen = [], [], set()
    for screen in sorted(args.screens.glob("*ScreenObject.swift")):
        for lineno, literal, exact in selector_literals(screen.read_text()):
            key = f"{screen.name}: {literal}"
            found = is_in_app(literal, exact, corpus)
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
