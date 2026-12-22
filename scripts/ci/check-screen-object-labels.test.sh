#!/usr/bin/env bash
set -euo pipefail

SCRIPT="$(dirname "$0")/check-screen-object-labels.py"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/app" "$work/screens"
failures=0

cat > "$work/app/AddSchoolView.swift" <<'SWIFT'
FormFieldWrapper(label: "School name", isRequired: true) {}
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

# ", required" is FormFieldWrapper's suffix for isRequired: true fields only. A plain literal with
# the same title elsewhere in the app must not satisfy it (the #846 rename slipped through that way).
printf 'Text("School Name")\n' > "$work/app/Collide.swift"
: > "$work/allow.txt"
write_screen "Cancel adding school" "School Name, required"
expect 1 "', required' title found only as a plain literal (not a required field label) is stale"
write_screen "Cancel adding school" "School name, required"
expect 0 "', required' title matching a required FormFieldWrapper label is found despite a colliding literal"
printf 'FormFieldWrapper(\n  error: nil,\n  isRequired: true,\n  label: "Graduation year"\n) {}\n' > "$work/app/Collide.swift"
write_screen "Cancel adding school" "Graduation year, required"
expect 0 "multi-line FormFieldWrapper call with any argument order counts as a required label"
printf 'FormFieldWrapper(label: "Graduation year", isRequired: false) {}\n' > "$work/app/Collide.swift"
expect 1 "FormFieldWrapper without isRequired: true does not supply a ', required' label"
rm "$work/app/Collide.swift"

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

# Helper that forwards through another helper: the literal is checked, and exactness comes
# from the helper that finally queries (subscript = whole string, predicate = fragment).
exact_chain='var a: XCUIElement { outer("Cancel adding school") }
func outer(_ x: String) -> XCUIElement { inner(x) }
func inner(_ y: String) -> XCUIElement { app.buttons[y] }'
write_raw "$exact_chain"
expect 0 "label passed through two chained helpers is found"
write_raw "${exact_chain/Cancel adding school/Cancel adding}"
expect 1 "stale label passed through two chained helpers is caught, and must be a whole string"

fragment_chain='var a: XCUIElement { outer("Cancel adding") }
func outer(_ x: String) -> XCUIElement { inner(x) }
func inner(_ y: String) -> XCUIElement {
  app.buttons.matching(NSPredicate(format: "label CONTAINS %@", y)).firstMatch
}'
write_raw "$fragment_chain"
expect 0 "fragment-ness propagates through a chained helper (a partial label is accepted)"
write_raw "${fragment_chain/Cancel adding/Gone label}"
expect 1 "stale fragment passed through a chained helper is caught"

# Helper that hands its parameter to an NSPredicate format argument.
predicate_helper='var a: XCUIElement { segment("Cancel adding") }
func segment(_ direction: String) -> XCUIElement {
  app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", direction)).firstMatch
}'
write_raw "$predicate_helper"
expect 0 "predicate-argument helper accepts a fragment of an app label"
write_raw "${predicate_helper/Cancel adding/Gone label}"
expect 1 "stale label passed to a predicate-argument helper is caught"

# Fragment forms that are not NSPredicate format strings.
write_raw 'var a: XCUIElement { app.staticTexts.containing(.any, identifier: "x").matching(identifier: "Cancel adding school").firstMatch }'
expect 0 "matching(identifier:) fragment present in the app"
write_raw 'var a: XCUIElement { app.staticTexts.containing(.any, identifier: "x").matching(identifier: "Gone label").firstMatch }'
expect 1 "matching(identifier:) fragment missing from the app is stale"
write_raw 'var a: Bool { app.buttons.firstMatch.label.contains("Cancel adding") }'
expect 0 "label.contains fragment present in the app"
write_raw 'var a: Bool { app.buttons.firstMatch.label.contains("Gone label") }'
expect 1 "label.contains fragment missing from the app is stale"

# An escaped quote in an app string must not turn the rest of the line into a comment.
printf 'Text("say \\" // Only here")\n' > "$work/app/Scorecard.swift"
write_raw 'var a: Bool { app.buttons.firstMatch.label.contains("Only here") }'
expect 0 "an escaped quote in an app string does not start a comment"

# label.hasPrefix / hasSuffix selectors, and fragments only count when they sit in a string literal.
printf 'let status = isRead ? "Read" : "Unread"\nvar hasUnread = false\n' > "$work/app/Scorecard.swift"
write_raw 'var a: Bool { app.cells.firstMatch.label.hasPrefix("Unread") }'
expect 0 "label.hasPrefix operand present in an app string"
printf 'let status = isRead ? "Seen" : "New"\nvar hasUnread = false\n' > "$work/app/Scorecard.swift"
expect 1 "label.hasPrefix operand renamed in the app is stale"
write_raw 'var a: Bool { app.cells.firstMatch.label.hasSuffix("Unread") }'
expect 1 "label.hasSuffix operand renamed in the app is stale"
write_raw 'var e: XCUIElement { app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '"'"'Event:'"'"'")).firstMatch }'
printf 'struct ActivityEvent: Identifiable {}\nlet title = "Linked event"\n' > "$work/app/Scorecard.swift"
expect 1 "a fragment that only appears in code (an identifier), not a string, is not satisfied"
printf 'let title = "Event: \\(name)"\n' > "$work/app/Scorecard.swift"
expect 0 "a fragment in the static part of an interpolated string is satisfied"
printf 'let title = "Row \\(hasUnread ? "Seen" : "New")"\n' > "$work/app/Scorecard.swift"
write_raw 'var a: Bool { app.cells.firstMatch.label.hasPrefix("Unread") }'
expect 1 "a fragment that only appears in the code of an interpolation is not satisfied"
write_raw 'var a: Bool { app.cells.firstMatch.label.hasPrefix("Seen") }'
expect 0 "a string literal nested inside an interpolation is app text"

if [ "$failures" -gt 0 ]; then
  echo "$failures screen-object label case(s) failed"
  exit 1
fi
echo "check-screen-object-labels: all cases pass"
