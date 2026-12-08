#!/usr/bin/env python3
"""Print failed tests from `xcresulttool get test-results tests` JSON.

  xcresult-failures.py tests.json            # markdown, for the GitHub issue
  xcresult-failures.py tests.json --oneline  # first failure, for a notification
  xcresult-failures.py tests.json --ids      # -only-testing ids, one per line
  xcresult-failures.py tests.json --recheck recheck.json
      # verdict line (flake / regression / inconclusive), then which tests did what

The first line of a failure message is the cause; the rest is XCUITest's
element dump, which goes in a collapsed block so the issue stays readable.
"""
import json
import sys

BUNDLE_TYPES = {"UI test bundle", "Unit test bundle"}


def test_cases(node, bundle="", suite=""):
    """Yield (bundle, suite, case node) for every test case under node."""
    kind = node.get("nodeType")
    if kind in BUNDLE_TYPES:
        bundle = node.get("name", bundle)
    if kind == "Test Suite":
        suite = node.get("name", suite)
    if kind == "Test Case":
        yield bundle, suite, node
        return
    for child in node.get("children", []):
        yield from test_cases(child, bundle, suite)


def load_cases(path):
    with open(path) as f:
        nodes = json.load(f).get("testNodes", [])
    return [c for n in nodes for c in test_cases(n)]


def failed_cases(cases):
    for bundle, suite, node in cases:
        if node.get("result") == "Failed":
            messages = [
                c.get("name", "")
                for c in node.get("children", [])
                if c.get("nodeType") == "Failure Message"
            ]
            yield bundle, suite, node.get("name", "?"), messages


def only_testing_id(bundle, suite, name):
    # xcodebuild matches XCTest methods without the "()" xcresulttool appends.
    return f"{bundle}/{suite}/{name.removesuffix('()')}"


def print_markdown(cases):
    for _, suite, name, messages in cases:
        print(f"- **`{suite}.{name}`**")
        for message in messages or ["(no failure message recorded)"]:
            first, _, rest = message.partition("\n")
            print(f"  - {first}")
            if rest.strip():
                print("    <details><summary>element dump</summary>\n")
                print("    ```")
                for line in rest.strip().splitlines():
                    print(f"    {line}")
                print("    ```\n    </details>")


def print_recheck(first, recheck_path):
    rerun = {
        only_testing_id(b, s, n.get("name", "?")): n.get("result")
        for b, s, n in load_cases(recheck_path)
    }
    again, passed, missing = [], [], []
    for bundle, suite, name, _ in first:
        result = rerun.get(only_testing_id(bundle, suite, name))
        label = f"`{suite}.{name}`"
        if result == "Failed":
            again.append(label)
        elif result == "Passed":
            passed.append(label)
        else:
            # A skip is not a pass: E2E tests XCTSkip when sign-in fails.
            missing.append(f"{label} ({result or 'not run'})")

    total = len(first)
    if again:
        print(f"regression: {len(again)} of {total} failed tests failed again on a re-run at the same commit")
    elif missing:
        print(f"inconclusive: the re-run gave no result for {len(missing)} of {total} failed tests")
    else:
        print(f"flake: all {total} failed tests passed on a re-run at the same commit")
    for heading, labels in (("Failed again", again), ("Passed on re-run", passed), ("No re-run result", missing)):
        if labels:
            print(f"\n{heading}: {', '.join(labels)}")


def main():
    first = list(failed_cases(load_cases(sys.argv[1])))
    args = sys.argv[2:]

    if "--recheck" in args:
        print_recheck(first, args[args.index("--recheck") + 1])
    elif "--ids" in args:
        for bundle, suite, name, _ in first:
            print(only_testing_id(bundle, suite, name))
    elif "--oneline" in args:
        if first:
            _, suite, name, messages = first[0]
            cause = messages[0].splitlines()[0] if messages else "no failure message"
            more = f" (+{len(first) - 1} more)" if len(first) > 1 else ""
            print(f"{suite}.{name}{more}: {cause[:160]}")
    else:
        print_markdown(first)


if __name__ == "__main__":
    main()
