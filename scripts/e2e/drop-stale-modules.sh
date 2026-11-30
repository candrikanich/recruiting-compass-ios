#!/usr/bin/env bash
# Drops precompiled Clang/Swift modules from a persistent DerivedData folder
# when Package.resolved has changed since the last build.
#
#   scripts/e2e/drop-stale-modules.sh <DerivedData dir> <Package.resolved>
#
# xcodebuild replaces a bumped package's headers but keeps the .pcm built from
# the old ones, then fails with "has been modified since the module file was
# built" on every later build (sentry-cocoa 9.30.1 -> 9.30.2, #681). CI clears
# these after a partial cache restore (#673); this is the same for local runs.
set -euo pipefail

derived=$1
resolved=$2
stamp="$derived/.package-resolved.sha256"
current="$(shasum -a 256 "$resolved" | cut -d' ' -f1)"

[ "$(cat "$stamp" 2>/dev/null)" = "$current" ] && exit 0

rm -rf "$derived/Build/Intermediates.noindex/SwiftExplicitPrecompiledModules" \
       "$derived/ModuleCache.noindex"
mkdir -p "$derived"
echo "$current" > "$stamp"
echo "Package.resolved changed since the last build: dropped precompiled modules"
