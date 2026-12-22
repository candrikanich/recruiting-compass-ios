#!/bin/sh
# Xcode Cloud: report the archive SDK (iPhone Duo check), upload the archive's dSYMs to Sentry so
# crash stack traces are symbolicated, then create/finalize the Sentry release with commits attached
# (suspect commits, "resolve in next release").
# Needs SENTRY_AUTH_TOKEN (Secret) in the workflow environment — an org auth token with
# project:releases and org:read scopes (see docs/RELEASE.md). Never fails the build: a missing
# upload only degrades stack traces and a missing release only loses commit attribution.

set -u

# Homebrew's sentry-cli tap stopped installing on current Xcode Cloud images (#313), so fetch a
# pinned release binary instead. Checksum is the Darwin-universal asset's SHA-256 from the
# getsentry/sentry-cli release page; bump version and checksum together.
SENTRY_CLI_VERSION="3.8.4"
SENTRY_CLI_SHA256="${SENTRY_CLI_SHA256:-b13d1efc827ba06b202e539c44e3ba3633b9b3f028e415de3392f320225ed91b}"
SENTRY_CLI_URL="${SENTRY_CLI_URL:-https://github.com/getsentry/sentry-cli/releases/download/$SENTRY_CLI_VERSION/sentry-cli-Darwin-universal}"

# Prints the path of a usable sentry-cli on stdout; on failure prints a warning to stderr and returns 1.
obtain_sentry_cli() {
  if command -v sentry-cli >/dev/null 2>&1; then
    command -v sentry-cli
    return 0
  fi
  dir=$(mktemp -d) || { echo "warning: could not create a temp dir for sentry-cli — skipping dSYM upload." >&2; return 1; }
  bin="$dir/sentry-cli"
  curl_err=$(curl --fail --silent --show-error --location --retry 3 --max-time 120 \
    --output "$bin" "$SENTRY_CLI_URL" 2>&1)
  curl_status=$?
  # Check the file too: curl has been seen exiting 0 on an unreadable file:// URL.
  if [ "$curl_status" -ne 0 ] || [ ! -s "$bin" ]; then
    echo "warning: could not download sentry-cli $SENTRY_CLI_VERSION (curl exit $curl_status: $curl_err) — skipping dSYM upload." >&2
    return 1
  fi
  actual=$(shasum -a 256 "$bin" | awk '{print $1}')
  if [ "$actual" != "$SENTRY_CLI_SHA256" ]; then
    echo "warning: sentry-cli checksum mismatch (expected $SENTRY_CLI_SHA256, got $actual) — skipping dSYM upload." >&2
    return 1
  fi
  chmod +x "$bin"
  echo "$bin"
}

if [ -n "${CI_POST_XCODEBUILD_SOURCE_ONLY:-}" ]; then
  return 0
fi

if [ "${CI_XCODEBUILD_ACTION:-}" != "archive" ] || [ -z "${CI_ARCHIVE_PATH:-}" ]; then
  exit 0
fi

# iPhone Duo (#219): only apps built with the iOS 27.1+ SDK get the full inner display; older
# SDKs are letterboxed. Report the archive SDK and warn (not fail, so hotfixes still ship).
MIN_DUO_SDK="27.1"
app_plist=$(ls -d "$CI_ARCHIVE_PATH"/Products/Applications/*.app/Info.plist 2>/dev/null | head -n 1)
sdk_name=unknown
if [ -f "$app_plist" ]; then
  sdk_name=$(/usr/libexec/PlistBuddy -c "Print :DTSDKName" "$app_plist" 2>/dev/null || echo unknown)
fi
echo "Archive built with SDK: $sdk_name"
if ! printf "%s\n" "${sdk_name#iphoneos}" | awk -v min="$MIN_DUO_SDK" -F. '
  $1 !~ /^[0-9]+$/ { exit 1 }
  { split(min, m, "."); exit !(($1 > m[1]) || ($1 == m[1] && $2 >= m[2])) }'; then
  echo "warning: archive SDK $sdk_name is below iphoneos$MIN_DUO_SDK — app will be letterboxed on iPhone Duo." >&2
fi

if [ -z "${SENTRY_AUTH_TOKEN:-}" ]; then
  echo "warning: SENTRY_AUTH_TOKEN not set — skipping Sentry dSYM upload." >&2
  exit 0
fi

if ! sentry_cli=$(obtain_sentry_cli); then
  exit 0
fi

"$sentry_cli" debug-files upload \
  --org chris-andrikanich \
  --project apple-ios \
  --include-sources \
  "$CI_ARCHIVE_PATH/dSYMs" \
  || echo "warning: Sentry dSYM upload failed." >&2

# Release name must match what the Cocoa SDK reports: <bundle id>@<version>+<build>.
plist_value() { /usr/libexec/PlistBuddy -c "Print :$1" "$app_plist" 2>/dev/null; }
bundle_id=$(plist_value CFBundleIdentifier)
short_version=$(plist_value CFBundleShortVersionString)
build_number=$(plist_value CFBundleVersion)
if [ -z "$bundle_id" ] || [ -z "$short_version" ] || [ -z "$build_number" ]; then
  echo "warning: could not read bundle id/version/build from the archive — skipping Sentry release." >&2
  exit 0
fi
release="$bundle_id@$short_version+$build_number"
echo "Sentry release: $release"

sentry_release() {
  "$sentry_cli" releases --org chris-andrikanich --project apple-ios "$@"
}

sentry_release new "$release" || echo "warning: Sentry release creation failed." >&2

# Run from the checkout so sentry-cli can read the git history. --auto needs the repo linked via
# Sentry's GitHub integration; --local sends the commits from git when it is not.
(
  cd "${CI_PRIMARY_REPOSITORY_PATH:-.}" || exit 1
  sentry_release set-commits "$release" --auto \
    || sentry_release set-commits "$release" --local --ignore-missing
) || echo "warning: could not attach commits to Sentry release $release." >&2

sentry_release finalize "$release" || echo "warning: Sentry release finalize failed." >&2

exit 0
