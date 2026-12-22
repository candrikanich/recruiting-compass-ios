#!/usr/bin/env bash
set -euo pipefail

SCRIPT="$(dirname "$0")/check-screen-object-labels.py"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/app" "$work/screens"
failures=0

cat > "$work/app/AddSchoolView.swift" <<'SWIFT'
FormFieldWrapper(title: "School name", required: true)
Button("Cancel adding school") {}
SWIFT
: > "$work/allow.txt"

write_screen() {
  printf 'var f: XCUIElement { app.buttons["%s"] }\nvar g: XCUIElement { fieldInput("%s") }\nfunc fieldInput(_ title: String) -> XCUIElement { app.otherElements[title] }\n' "$1" "$2" \
    > "$work/screens/AddSchoolScreenObject.swift"
}

run() { python3 "$SCRIPT" --app "$work/app" --screens "$work/screens" --allowlist "$work/allow.txt" 2>&1; }

expect() {
  local want="$1" label="$2" output code=0
  output="$(run)" || code=$?
  if [ "$code" != "$want" ]; then
    echo "FAIL: $label — expected exit $want, got $code"
    echo "$output"
    failures=$((failures + 1))
  fi
}

write_screen "Cancel adding school" "School name, required"
expect 0 "labels present, composed ', required' suffix accepted"

write_screen "Cancel adding school" "School Name, required"
expect 1 "case-only rename (the #846 failure) is stale"
output="$(run || true)"
grep -q 'AddSchoolScreenObject.swift:2: "School Name, required"' <<< "$output" || { echo "FAIL: stale output must name file, line, literal"; failures=$((failures + 1)); }

write_screen "Cancel" "School name, required"
expect 1 "renamed button label is stale"

write_screen "Cancel adding school" "School name, required"
printf 'AddSchoolScreenObject.swift: Gone label\n' > "$work/allow.txt"
expect 1 "allowlist entry the screen object no longer uses must be removed"

write_screen "Cancel adding school" "School Name, required"
printf 'AddSchoolScreenObject.swift: School Name, required\n' > "$work/allow.txt"
expect 0 "baselined stale literal is tolerated"

write_screen "Cancel adding school" "School name, required"
printf 'AddSchoolScreenObject.swift: School name, required\n' > "$work/allow.txt"
expect 1 "allowlist entry that now matches the app must be removed"

write_raw() { printf '%s\n' "$1" > "$work/screens/AddSchoolScreenObject.swift"; }
printf 'Text("Student size")\n' > "$work/app/Scorecard.swift"
: > "$work/allow.txt"

write_raw 'var s: XCUIElement { app.staticTexts.matching(NSPredicate(format: "label CONTAINS '"'"'Student size'"'"'")).firstMatch }'
expect 0 "predicate operand present in the app"
write_raw 'var s: XCUIElement { app.staticTexts.matching(NSPredicate(format: "label CONTAINS '"'"'Student Size'"'"'")).firstMatch }'
expect 1 "predicate operand renamed in the app is stale"

printf '// Student Size\n/* Student Size */\nText("Student size")\n' > "$work/app/Scorecard.swift"
expect 1 "a comment in the app must not satisfy a stale selector"
printf 'let url = "https://example.com//Student Size"\n' > "$work/app/Scorecard.swift"
expect 0 "text after // inside a string literal is still app text"
printf 'Text("Student size")\n' > "$work/app/Scorecard.swift"

helper='var a: XCUIElement { picker("Cancel adding school") }
func picker(_ label: String) -> XCUIElement { app.buttons[label] }'
write_raw "$helper"
expect 0 "label passed through a forwarding helper is found"
write_raw "${helper/Cancel adding school/Cancel adding}"
expect 1 "stale label passed through a forwarding helper is caught"
write_raw 'var a: String { note("Not a selector") }
func note(_ text: String) -> String { text }'
expect 0 "helper that does not query an element is ignored"

if [ "$failures" -gt 0 ]; then
  echo "$failures screen-object label case(s) failed"
  exit 1
fi
echo "check-screen-object-labels: all cases pass"
