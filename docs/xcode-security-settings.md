# Xcode Security Settings

Decisions on security build settings and entitlements for The Recruiting Compass iOS app (target
`TheRecruitingCompass`). Update this file whenever a setting changes. Never delete an entry; move it to
the section that now applies and keep the earlier reasoning.

Audit: 2026-12-09, Apple's `audit-xcode-security-settings` skill. The app is pure Swift, with no C, C++
or Objective-C sources of its own; dependencies come from SPM.

Where settings live: the project-level `baseConfigurationReference` is the gitignored `Release.xcconfig`,
which Xcode Cloud writes in `ci_post_clone.sh`. Committed settings therefore go in `project.pbxproj`.

## Enabled settings

None beyond Xcode's defaults.

## Disabled settings

None.

## Deferred

- `ENABLE_ENHANCED_SECURITY` (project level). Enabled in #779 on 2026-12-09, reverted the same day.
  It cascades to `ENABLE_POINTER_AUTHENTICATION`, which adds an `arm64e` slice to device builds. A
  local unsigned Release device build (`generic/platform=iOS`) and the unit tests passed. Xcode Cloud's
  Archive action failed on every run after the merge (runs 278–280), however: the SPM modules
  (Supabase, Auth, PostgREST, Helpers, PostHog, RevenueCat) were emitted only as
  `arm64-apple-ios.swiftmodule` ("built for incompatible target"), so the `arm64e` app compile could
  not resolve them. Nothing reached TestFlight while it was on.
  Earlier notes, still true: PostHog's objects lack Objective-C `class_ro_t` pointer signing (11
  harmless `ld` warnings); `Sentry.framework` ships an `arm64e` slice.
  Next step: reproduce with `xcodebuild archive` on the Xcode version the Xcode Cloud workflow uses,
  find why the package modules skip `arm64e`, and re-enable only after an Xcode Cloud archive on a
  branch workflow succeeds. Then smoke-test that TestFlight build on a physical iPhone (launch,
  sign-in, photo upload, a forced Sentry test crash) before it goes to review.
- `com.apple.security.hardened-process` entitlement family (`enhanced-security-version-string` "2",
  `hardened-heap`, `dyld-ro`): without these the runtime protections stay off. Depends on the build
  setting above. Deferred because the effect on Xcode Cloud signing and provisioning can't be checked
  from a local unsigned build, and the runtime effect needs a device.
  Next step: add the capability in Xcode (Signing & Capabilities > Enhanced Security), archive through
  Xcode Cloud, and smoke-test the TestFlight build on a device.
- `com.apple.security.hardened-process.platform-restrictions-string` "2": turns insecure Mach-message
  patterns into crashes. Sentry (`SentryCrashMonitor_MachException.c`) and PostHog's vendored
  PLCrashReporter (`PLCrashMachExceptionServer.m`) both run Mach exception servers on raw `mach_msg`,
  which is the case
  Apple's decision guide marks as needing testing and possibly fixes. Enable only after a forced test
  crash on a device still reaches Sentry with this entitlement on.
- `com.apple.security.hardened-process.checked-allocations` (hardware memory tagging, soft mode):
  needs an A19 or later device to test, and depends on the entitlement family above.
- `ENABLE_HARDWARE_CHECKED_POINTER_ARITHMETIC_SLICE` and the
  `enforce-checked-pointer-arithmetic-overflow` entitlement: there's no soft mode and enforcement
  needs A20 Pro hardware; depends on memory tagging above.
- Compiler, static-analyzer and clang-tidy warning groups (`GCC_WARN_ABOUT_RETURN_TYPE`,
  `CLANG_ANALYZER_SECURITY_*`, `CLANG_TIDY_BUGPRONE_*`, ...): not applicable; they cover C-family
  sources and the app has none. SwiftLint covers the Swift side.
