# CLAUDE.md

## ⚠️ Path Structure — Read First

The repo root is **not** the Xcode project. All source, tests, and builds live one level deeper:

| What | Path from repo root |
|---|---|
| Source files | `TheRecruitingCompass/TheRecruitingCompass/` |
| Unit tests | `TheRecruitingCompass/TheRecruitingCompassTests/` |
| UI tests | `TheRecruitingCompass/TheRecruitingCompassUITests/` |
| Xcode project | `TheRecruitingCompass/TheRecruitingCompass.xcodeproj` |

**All `xcodebuild` commands must run from `TheRecruitingCompass/` (the Xcode project wrapper), not the repo root.**

When editing or creating source files, always use the full double-nested path, e.g.:
- ✅ `TheRecruitingCompass/TheRecruitingCompass/Features/Auth/Views/LoginView.swift`
- ❌ `TheRecruitingCompass/Features/Auth/Views/LoginView.swift` (wrong — one level too shallow)

---

## Build & Test

`make build`, `make test`, `make test-unit`, `make test-unit-fast` (see `Makefile`), or `xcodebuild build -scheme TheRecruitingCompass` from `TheRecruitingCompass/`; tests go through `scripts/run-ios-tests.sh` (below).

- **Simulator names churn** between Xcode betas — run `xcrun simctl list devices available | grep iPhone` and target by `id=` rather than assuming `name=iPhone 17` exists.
- CI uses `platform=iOS Simulator,OS=latest,name=iPhone 16` with explicit boot; `OS=latest` prevents xcodebuild from selecting unstable simulator clones.
- **Run simulator tests only through `scripts/run-ios-tests.sh`** (`--help` for flags). It holds one machine-wide
  lock because every agent, worktree and the nightly share this Mac's simulators. Wait for its last line
  (`** TEST SUCCEEDED **` / `** TEST FAILED **`), not `started`. Exit 75 = lock wait gave up (`python3 scripts/sim_sweep.py --tests-running` shows the holder), 70 = simulator error
  (not a test result), 124 = stalled: report it, don't retry in a loop.
- Shared Mac: never shut down/erase all simulators, keep-listed devices, or DerivedData. Name throwaway simulators
  `trc-<issue>`/`agent-<label>` so the hourly sweep deletes them.
- **~3700 unit tests.** The full suite exceeds 10 minutes — run the affected test classes via `--only` for fast evidence and trust the exit code.

### Environment Configuration

DEBUG runs read `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `API_BASE_URL` from a **local (unshared) scheme's** Run environment variables; archived builds read only `Release.xcconfig` (gitignored). Full setup: `docs/CONFIGURATION.md`.

**App Store builds go through Xcode Cloud** — `ci_scripts/ci_post_clone.sh` writes `Release.xcconfig` from the workflow
environment. Local archives (beta Xcode) are for internal TestFlight only; App Store Connect rejects them.

**`API_BASE_URL` is required**, not optional — family creation (signup/onboarding) has no direct-Supabase fallback and throws without it, and the dashboard Action Items widget silently shows empty.

---

## Architecture Overview

Schools is the **clean-architecture reference**. Other features still use feature-MVVM. See `docs/CLEAN_ARCHITECTURE.md`.

Views call `SchoolsFactory.makeListViewModel()` (etc.). Do not construct `SchoolsRepositoryImpl` in a view.

`SchoolsManaging` and `SchoolsServiceImpl` remain as typealiases so unconverted features keep compiling.

**MVVM rules (non-Schools features, until converted):**
- **Service** = Data fetching only (no UI state, no @Published)
- **ViewModel** = State management (@Observable, plain properties, async methods)
- **View** = Display state + call ViewModel methods (no business logic)
- **@MainActor** = Required on all ViewModels; Services are NOT @MainActor
- **Protocol-based DI** = All services have protocol interfaces for testing

**Platform floor:** the app targets **iOS 18.0** in Swift 5 language mode. The vendored `swiftui-pro` skill assumes
iOS 26; any API newer than iOS 18 needs an `#available` check with a fallback, and don't propose raising the target.

---

## Accessibility (WCAG AA Compliant)

**Requirements:**
- All interactive elements have `.accessibilityLabel()`
- Form fields grouped with `.accessibilityElement(children: .combine)`
- Decorative icons hidden with `.accessibilityHidden(true)`
- Text uses semantic fonts (.title, .body, .caption) so it scales with Dynamic Type; a fixed
  `.system(size:)` is fine only for SF Symbol/icon sizing
- Button hit targets minimum 44x44pt

---

## Forms & Touch

- Validate on blur (`ValidateOnBlurModifier`), never in `onChange` of the text. Re-check while typing only once an error shows
  (`didSet` on the view model field). Validate everything on submit and focus the first field in `firstInvalid(in:)`.
- Error banners are for request and server errors only; field errors sit under their field.
- Disable Submit only while saving, never for a missing or invalid field.
- Every submit handler starts with `guard !isLoading`; disabling the button is not enough.
- Clear a form only after the save succeeds. Show every failure on screen, not only in logs or to VoiceOver.
- Tap targets are at least 44x44pt without overlapping.
- Long user text truncates or wraps, with the full value reachable by tap. Check large Dynamic Type sizes.
- Set `keyboardType`, `textContentType`, capitalization and autocorrection on every field. Turn off autofill for someone
  else's details.
- Images have fixed dimensions and a fallback.

## Creating New Screens

**Xcode project:** This repo uses `PBXFileSystemSynchronizedRootGroup`; new .swift files are included automatically. Do **not** run `scripts/add_files_to_xcode.rb` — it corrupts the project file.

Start from `TheRecruitingCompass/UI/Screens/_ScreenTemplate/`; workflow in `TheRecruitingCompass/UI/Screens/HOW_TO_CREATE_SCREENS.md`.

---

## Project Guidelines

- **Never save working files to root** - use `planning/`, `docs/`, etc.
- Test files mirror source structure
- User-facing strings follow the web repo's `docs/design/voice-guide.md` (shared with web for parity); never show `error.localizedDescription` to users

---

## Releases & Versioning

The app is live; old versions stay installed for months. Follow `docs/RELEASE.md`; the `release` skill (`/release`)
walks a release stage by stage from `scripts/release/release-status.mjs`. Rules that affect everyday work:
- **New web-API `URLRequest`s must call `request.addClientHeaders()`** (Supabase requests get them automatically).
- **Server changes are expand-then-contract** — never remove/rename a column, endpoint or response field that an
  iOS version ≥ `app_config.ios_minimum_version` still reads.
- `MARKETING_VERSION` stays numeric `X.Y.Z`; bump it with `fastlane bump_version type:patch|minor|major`, never by hand.
- User-visible features get a `WhatsNewCatalog` entry + `fastlane/metadata/en-US/release_notes.txt` text — drafted per
  release by the `whats-new` skill (`.claude/skills/whats-new`) from `scripts/release/changes-since-release.sh`.

Article takeaways live in `planning/reading-notes.md` (search when relevant); `planning/lessons.md` holds lessons from real work.
