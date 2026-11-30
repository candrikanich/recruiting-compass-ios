#!/usr/bin/env bash
# Exercises drop-stale-modules.sh against a scratch DerivedData folder.
#
#   scripts/e2e/test-drop-stale-modules.sh
set -euo pipefail

SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/drop-stale-modules.sh"
FAILURES=0

check() {
  local name=$1
  shift
  if "$@"; then
    echo "ok   $name"
  else
    echo "FAIL $name"
    FAILURES=$((FAILURES + 1))
  fi
}

seed_modules() {
  mkdir -p "$1/Build/Intermediates.noindex/SwiftExplicitPrecompiledModules" "$1/ModuleCache.noindex"
  touch "$1/Build/Intermediates.noindex/SwiftExplicitPrecompiledModules/Sentry-X.pcm"
  touch "$1/ModuleCache.noindex/Session.modulevalidation"
}

modules_present() {
  [ -e "$1/Build/Intermediates.noindex/SwiftExplicitPrecompiledModules/Sentry-X.pcm" ] &&
    [ -e "$1/ModuleCache.noindex/Session.modulevalidation" ]
}

modules_gone() {
  [ ! -e "$1/Build/Intermediates.noindex/SwiftExplicitPrecompiledModules" ] &&
    [ ! -e "$1/ModuleCache.noindex" ]
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
derived="$tmp/DerivedData"
resolved="$tmp/Package.resolved"
echo '{"pins":[{"identity":"sentry-cocoa","state":{"version":"9.30.1"}}]}' > "$resolved"

# A DerivedData folder built before this script existed has no stamp, so it
# may hold modules from older package headers (#681).
seed_modules "$derived"
bash "$SCRIPT" "$derived" "$resolved" >/dev/null
check "no stamp: drops precompiled modules" modules_gone "$derived"

seed_modules "$derived"
bash "$SCRIPT" "$derived" "$resolved" >/dev/null
check "unchanged Package.resolved: keeps precompiled modules" modules_present "$derived"

echo '{"pins":[{"identity":"sentry-cocoa","state":{"version":"9.30.2"}}]}' > "$resolved"
bash "$SCRIPT" "$derived" "$resolved" >/dev/null
check "changed Package.resolved: drops precompiled modules" modules_gone "$derived"

rm -rf "$derived"
bash "$SCRIPT" "$derived" "$resolved" >/dev/null
check "first run with no DerivedData: succeeds" test -d "$derived"

[ "$FAILURES" -eq 0 ] || { echo "$FAILURES failed"; exit 1; }
echo "all passed"
