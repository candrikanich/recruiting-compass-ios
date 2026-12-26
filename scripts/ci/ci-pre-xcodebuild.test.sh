#!/usr/bin/env bash
# Self-test for ci_pre_xcodebuild.sh: archive builds fail without SENTRY_DSN, other actions don't.
set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")/../.." && pwd)/TheRecruitingCompass/ci_scripts/ci_pre_xcodebuild.sh"
sandbox="$(mktemp -d)"
trap 'rm -rf "$sandbox"' EXIT
failures=0

fail() { echo "FAIL: $1"; failures=$((failures + 1)); }

run_script() { # extra env assignments as args; sets $out and $code
  set +e
  out="$(env -i HOME="$sandbox" PATH=/usr/bin:/bin TMPDIR="$sandbox" "$@" /bin/sh "$SCRIPT" 2>&1)"
  code=$?
  set -e
}

# (a) archive without a DSN (unset, then empty) fails and names the variable and where to set it
for label in unset empty; do
  if [ "$label" = empty ]; then run_script CI_XCODEBUILD_ACTION=archive SENTRY_DSN=; else run_script CI_XCODEBUILD_ACTION=archive; fi
  [ "$code" -ne 0 ] || fail "(a:$label) exit code 0, expected non-zero"
  grep -q "error: SENTRY_DSN is not set" <<<"$out" || fail "(a:$label) no SENTRY_DSN error: $out"
  grep -q "Xcode Cloud → workflow → Environment" <<<"$out" || fail "(a:$label) no pointer to the workflow environment: $out"
done

# (b) archive with a DSN passes silently
run_script CI_XCODEBUILD_ACTION=archive SENTRY_DSN=https://key@o1.ingest.sentry.io/2
[ "$code" -eq 0 ] || fail "(b) exit code $code, expected 0: $out"
[ -z "$out" ] || fail "(b) unexpected output: $out"

# (c) non-archive actions (and an empty action) pass without a DSN
for action in build test-without-building build-for-testing analyze ""; do
  run_script CI_XCODEBUILD_ACTION="$action"
  [ "$code" -eq 0 ] || fail "(c:'$action') exit code $code, expected 0: $out"
done

# (d) CI_XCODEBUILD_ACTION not defined at all (env -i leaves it unset) passes without a DSN
run_script
[ "$code" -eq 0 ] || fail "(d) action unset: exit code $code, expected 0: $out"

if [ "$failures" -gt 0 ]; then
  echo "$failures ci_pre_xcodebuild case(s) failed"
  exit 1
fi
echo "ci_pre_xcodebuild: all cases pass"
