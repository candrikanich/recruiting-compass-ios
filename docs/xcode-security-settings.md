# Xcode Security Settings

Decisions on security build settings and entitlements for The Recruiting Compass iOS app (target
`TheRecruitingCompass`). Update this file whenever a setting changes. Never delete an entry; move it to
the section that now applies and keep the earlier reasoning.

Audit: 2026-12-09, Apple's `audit-xcode-security-settings` skill. The app is pure Swift, with no C, C++
or Objective-C sources of its own; dependencies come from SPM.

Where settings live: the project-level `baseConfigurationReference` is the gitignored `Release.xcconfig`,
which Xcode Cloud writes in `ci_post_clone.sh`. Committed settings therefore go in `project.pbxproj`.

## Enabled settings

- `ENABLE_ENHANCED_SECURITY` (project level, Debug and Release). It cascades to:
  - `ENABLE_POINTER_AUTHENTICATION` — device builds now contain an `arm64e` slice next to `arm64`.
    Simulator builds drop `arm64e` automatically. Every dependency links as `arm64e`; `Sentry.framework`
    ships an `arm64e` slice.
  - `ENABLE_SECURITY_COMPILER_WARNINGS`, `GCC_WARN_SHADOW`, `CLANG_WARN_EMPTY_BODY`, typed-allocator
    support, C++ stdlib hardening — these affect C-family code only, so for this app they cover SPM
    dependencies compiled from source.

  Known linker warning: PostHog's objects aren't built with Objective-C `class_ro_t` pointer signing, so
  the linker disables that one sub-feature for the whole app (11 `ld: warning: ... class_ro_t pointer
  signing` lines in a device build). Harmless; it goes away if PostHog adopts it.

  **Before shipping:** verified with a Release device build (`generic/platform=iOS`, unsigned) and the
  unit tests on the simulator. The `arm64e` slice has **not** been run on a device yet: the first
  TestFlight build carrying this change must be smoke-tested on a physical iPhone (launch, sign-in,
  photo upload, a forced Sentry test crash) before it goes to review.

## Disabled settings

None.

## Deferred

- `com.apple.security.hardened-process` entitlement family (`enhanced-security-version-string` "2",
  `hardened-heap`, `dyld-ro`): without these the runtime protections stay off, so only the compile-time
  half of Enhanced Security is active. Deferred because the effect on Xcode Cloud signing and
  provisioning can't be checked from a local unsigned build, and the runtime effect needs a device.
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
