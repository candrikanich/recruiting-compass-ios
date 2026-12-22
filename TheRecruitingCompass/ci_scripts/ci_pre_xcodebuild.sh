#!/bin/sh
# Xcode Cloud: runs before each xcodebuild action. Fails archive builds (TestFlight / App Store)
# that have no SENTRY_DSN, because a release shipped without it cannot report crashes.
#
# This lives here and not in ci_post_clone.sh because CI_XCODEBUILD_ACTION ("the xcodebuild
# command that Xcode Cloud is about to perform") is only defined once an action is about to run;
# Apple's environment variable reference doesn't promise it during the clone step.
# ci_post_clone.sh keeps a warning for the non-archive case.

set -eu

if [ "${CI_XCODEBUILD_ACTION:-}" = "archive" ] && [ -z "${SENTRY_DSN:-}" ]; then
  echo "error: SENTRY_DSN is not set in the Xcode Cloud workflow environment." >&2
  echo "error: Archive builds must report crashes. Set it in App Store Connect → Xcode Cloud → workflow → Environment." >&2
  exit 1
fi
