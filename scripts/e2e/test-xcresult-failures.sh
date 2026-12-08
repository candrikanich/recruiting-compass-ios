#!/usr/bin/env bash
# Exercises xcresult-failures.py against small `xcresulttool get test-results
# tests` fixtures shaped like a real nightly bundle (Test Plan > UI test bundle
# > Test Suite > Test Case).
#
#   scripts/e2e/test-xcresult-failures.sh
set -euo pipefail

SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/xcresult-failures.py"
FAILURES=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# $1 = file, then "Suite/testName()=Result[:message]" per case.
fixture() {
  local file=$1
  shift
  python3 -I -c '
import json, sys
suites = {}
for spec in sys.argv[2:]:
    ident, _, rest = spec.partition("=")
    result, _, message = rest.partition(":")
    suite, name = ident.split("/")
    case = {"nodeType": "Test Case", "name": name, "nodeIdentifier": ident, "result": result}
    if message:
        case["children"] = [{"nodeType": "Failure Message", "name": message}]
    suites.setdefault(suite, []).append(case)
bundle = {"nodeType": "UI test bundle", "name": "TheRecruitingCompassUITests",
          "children": [{"nodeType": "Test Suite", "name": s, "children": c} for s, c in suites.items()]}
json.dump({"testNodes": [{"nodeType": "Test Plan", "name": "TheRecruitingCompass", "children": [bundle]}]},
          open(sys.argv[1], "w"))
' "$file" "$@"
}

expect() {
  local name=$1 output=$2 pattern=$3
  if ! grep -qE -- "$pattern" <<<"$output"; then
    echo "FAIL [$name]: expected /$pattern/ in:"
    sed 's/^/    /' <<<"$output"
    FAILURES=$((FAILURES + 1))
  fi
}

expect_not() {
  local name=$1 output=$2 pattern=$3
  if grep -qE -- "$pattern" <<<"$output"; then
    echo "FAIL [$name]: did not expect /$pattern/ in:"
    sed 's/^/    /' <<<"$output"
    FAILURES=$((FAILURES + 1))
  fi
}

fixture "$TMP/first.json" \
  "LoginE2ETests/testSignIn()=Failed:XCTAssertTrue failed - button not found" \
  "LoginE2ETests/testSignOut()=Passed" \
  "AddSchoolE2ETests/testAddSchool_byName()=Failed:timed out"

out="$(python3 -I "$SCRIPT" "$TMP/first.json" --ids)"
expect "ids" "$out" "^TheRecruitingCompassUITests/LoginE2ETests/testSignIn$"
expect "ids" "$out" "^TheRecruitingCompassUITests/AddSchoolE2ETests/testAddSchool_byName$"
expect_not "ids" "$out" "testSignOut"
expect "ids" "$(wc -l <<<"$out" | tr -d ' ')" "^2$"

fixture "$TMP/flake.json" \
  "LoginE2ETests/testSignIn()=Passed" \
  "AddSchoolE2ETests/testAddSchool_byName()=Passed"
out="$(python3 -I "$SCRIPT" "$TMP/first.json" --recheck "$TMP/flake.json")"
expect "flake" "$(head -1 <<<"$out")" "^flake: all 2 failed tests passed on a re-run at the same commit$"

fixture "$TMP/regression.json" \
  "LoginE2ETests/testSignIn()=Failed:XCTAssertTrue failed - button not found" \
  "AddSchoolE2ETests/testAddSchool_byName()=Passed"
out="$(python3 -I "$SCRIPT" "$TMP/first.json" --recheck "$TMP/regression.json")"
expect "regression" "$(head -1 <<<"$out")" "^regression: 1 of 2 failed tests failed again on a re-run at the same commit$"
expect "regression" "$out" "Failed again.*LoginE2ETests\.testSignIn"
expect "regression" "$out" "Passed on re-run.*AddSchoolE2ETests\.testAddSchool_byName"

fixture "$TMP/partial.json" "LoginE2ETests/testSignIn()=Passed"
out="$(python3 -I "$SCRIPT" "$TMP/first.json" --recheck "$TMP/partial.json")"
expect "inconclusive" "$(head -1 <<<"$out")" "^inconclusive: the re-run gave no result for 1 of 2 failed tests$"

fixture "$TMP/skipped.json" \
  "LoginE2ETests/testSignIn()=Skipped" \
  "AddSchoolE2ETests/testAddSchool_byName()=Passed"
out="$(python3 -I "$SCRIPT" "$TMP/first.json" --recheck "$TMP/skipped.json")"
expect "skipped is not a pass" "$(head -1 <<<"$out")" "^inconclusive:"

out="$(python3 -I "$SCRIPT" "$TMP/first.json" --oneline)"
expect "oneline unchanged" "$out" "^LoginE2ETests\.testSignIn\(\) \(\+1 more\): XCTAssertTrue failed - button not found$"
out="$(python3 -I "$SCRIPT" "$TMP/first.json")"
expect "markdown unchanged" "$out" '^- \*\*`AddSchoolE2ETests\.testAddSchool_byName\(\)`\*\*$'

if [ "$FAILURES" -gt 0 ]; then
  echo "$FAILURES expectation(s) failed"
  exit 1
fi
echo "all xcresult-failures expectations passed"
