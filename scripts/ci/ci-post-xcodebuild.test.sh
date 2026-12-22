#!/usr/bin/env bash
# Self-test for ci_post_xcodebuild.sh: sentry-cli must come from a checksum-verified download
# (no Homebrew), and the script must exit 0 whatever happens.
set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")/../.." && pwd)/TheRecruitingCompass/ci_scripts/ci_post_xcodebuild.sh"
sandbox="$(mktemp -d)"
trap 'rm -rf "$sandbox"' EXIT
failures=0

fail() { echo "FAIL: $1"; failures=$((failures + 1)); }

archive="$sandbox/App.xcarchive"
mkdir -p "$archive/Products/Applications/App.app" "$archive/dSYMs"
cat > "$archive/Products/Applications/App.app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>DTSDKName</key><string>iphoneos27.1</string>
<key>CFBundleIdentifier</key><string>com.example.app</string>
<key>CFBundleShortVersionString</key><string>1.2.3</string>
<key>CFBundleVersion</key><string>45</string>
</dict></plist>
PLIST

# Fake release asset: records every invocation so the test can see what ran.
asset="$sandbox/sentry-cli-asset"
calls="$sandbox/calls.log"
cat > "$asset" <<ASSET
#!/bin/sh
echo "\$@" >> "$calls"
ASSET
asset_sha="$(shasum -a 256 "$asset" | awk '{print $1}')"

run_script() { # extra env assignments as args; sets $out and $code
  : > "$calls"
  set +e
  out="$(env -i HOME="$sandbox" PATH=/usr/bin:/bin TMPDIR="$sandbox" \
    CI_XCODEBUILD_ACTION=archive CI_ARCHIVE_PATH="$archive" SENTRY_AUTH_TOKEN=test-token \
    "$@" /bin/sh "$SCRIPT" 2>&1)"
  code=$?
  set -e
}

# (a) good binary: downloaded, verified, and used to upload the dSYMs
run_script SENTRY_CLI_URL="file://$asset" SENTRY_CLI_SHA256="$asset_sha"
[ "$code" -eq 0 ] || fail "(a) exit code $code, expected 0"
grep -q "debug-files upload --org chris-andrikanich --project apple-ios --include-sources $archive/dSYMs" "$calls" \
  || fail "(a) dSYM upload was not invoked with the dSYMs path: $(cat "$calls")"
grep -q "releases --org chris-andrikanich --project apple-ios new com.example.app@1.2.3+45" "$calls" \
  || fail "(a) release was not created"

# (b) checksum mismatch: warn, never run the binary
run_script SENTRY_CLI_URL="file://$asset" SENTRY_CLI_SHA256="$(printf 'x' | shasum -a 256 | awk '{print $1}')"
[ "$code" -eq 0 ] || fail "(b) exit code $code, expected 0"
grep -q "warning: sentry-cli checksum mismatch" <<<"$out" || fail "(b) no checksum warning: $out"
[ ! -s "$calls" ] || fail "(b) binary ran despite checksum mismatch"

# (c) download failure: warn with curl's reason, still exit 0
run_script SENTRY_CLI_URL="file://$sandbox/does-not-exist" SENTRY_CLI_SHA256="$asset_sha"
[ "$code" -eq 0 ] || fail "(c) exit code $code, expected 0"
grep -q "warning: could not download sentry-cli" <<<"$out" || fail "(c) no download warning: $out"
[ ! -s "$calls" ] || fail "(c) binary ran despite failed download"

# (d) sentry-cli already on PATH is used without downloading
mkdir "$sandbox/bin"
cp "$asset" "$sandbox/bin/sentry-cli"
chmod +x "$sandbox/bin/sentry-cli"
run_script PATH="$sandbox/bin:/usr/bin:/bin" SENTRY_CLI_URL="file://$sandbox/does-not-exist"
[ "$code" -eq 0 ] || fail "(d) exit code $code, expected 0"
grep -q "debug-files upload" "$calls" || fail "(d) PATH sentry-cli not used: $out"

if [ "$failures" -gt 0 ]; then
  echo "$failures ci_post_xcodebuild case(s) failed"
  exit 1
fi
echo "ci_post_xcodebuild: all cases pass"
