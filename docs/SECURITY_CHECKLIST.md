# Pre-Launch Security Checklist

Cross-platform (iOS + web) pre-launch security audit, run before every public
launch/major release. Last full audit: 2026-09-20.

**Status on 2026-12-31:** every issue the 2026-09-20 audit filed is closed (web #912, #913 and #914, iOS #180 and
#181), so read the FAIL marks below as history, not as the current state. A newer security review
ran on 2026-12-29. Its work is tracked on the project board, and the incident response plan lives in the web repo at
`docs/operations/incident-response.md`. Run this checklist again before the next public launch.

Audits are read-only investigations by Claude Code subagents — findings should
be spot-checked, not treated as ground truth, especially anything marked
NEEDS-HUMAN-VERIFICATION.

## How to re-run

1. Ask Claude to audit iOS (`recruiting-compass-ios`) and web
   (`recruiting-compass-web`) in parallel against the items below.
2. File a GitHub issue per repo for each confirmed FAIL.
3. Update this table with the date and issue links.

## Results — 2026-09-20

| # | Item | iOS | Web |
|---|---|---|---|
| 1 | Secure API keys / no hardcoded secrets | PASS | PASS |
| 2 | `.env` files hidden | PASS | PASS |
| 3 | No hardcoded secrets in source | PASS (see note) | PASS |
| 4 | Authentication required | PASS | PASS |
| 5 | Permissions verified server-side, no trusted client user IDs | PASS | PASS |
| 6 | User data isolation / RLS | NEEDS-VERIFICATION — iOS queries Supabase directly with the anon key (not the web service-role path); RLS policy behavior not independently exercised, see [#912](https://github.com/candrikanich/recruiting-compass-web/issues/912) for the related web finding | **FAIL** — [#912](https://github.com/candrikanich/recruiting-compass-web/issues/912) |
| 7 | Admin routes protected | PASS (N/A, no admin UI) | PASS |
| 8 | Production debug mode disabled | PASS | PASS |
| 9 | Detailed errors hidden from users | minor gaps, [#180](https://github.com/candrikanich/recruiting-compass-ios/issues/180) | PASS, 1 item folded into [#914](https://github.com/candrikanich/recruiting-compass-web/issues/914) |
| 10 | Input validation server-side | PASS (spot-checked) | **FAIL** — [#913](https://github.com/candrikanich/recruiting-compass-web/issues/913) |
| 11 | Sanitize user content | N/A (native UI) | PASS |
| 12 | File uploads secured | PASS | PASS |
| 13 | SQL/NoSQL injection | N/A (no raw SQL) | PASS |
| 14 | Rate limiting on login/signup | informational FAIL (client-side only), [#181](https://github.com/candrikanich/recruiting-compass-ios/issues/181) — server-side already enforces this | PASS |
| 15 | Git history for secrets | PASS, historical anon-key commits noted (not urgent, anon keys are public-by-design) | PASS |
| 16 | Security headers / CORS | N/A (native) | PASS, verification item folded into [#914](https://github.com/candrikanich/recruiting-compass-web/issues/914) |
| 17 | Keychain / session storage (iOS-specific) | PASS | — |

## Confirmed issues filed

- **[web #912](https://github.com/candrikanich/recruiting-compass-web/issues/912)** — P0. RLS bypassed on 114/117 Supabase-touching API routes via service-role client. This confirms item #6 FAIL on web. iOS does not go through this service-role path — it queries Supabase directly with the anon key — so item #6 on iOS is NEEDS-VERIFICATION against the RLS policies themselves, not a consequence of this bug.
- **[web #913](https://github.com/candrikanich/recruiting-compass-web/issues/913)** — Only 16% Zod coverage across API routes; unauthenticated/high-exposure routes (signup, signup-minor, inbound-email webhook) have no schema validation.
- **[web #914](https://github.com/candrikanich/recruiting-compass-web/issues/914)** — Verification bundle: prod error handler default behavior, single-instance rate-limit store, no explicit CORS allowlist for iOS API consumers.
- **[iOS #180](https://github.com/candrikanich/recruiting-compass-ios/issues/180)** — Two raw system error strings shown to users instead of friendly app-defined messages.
- **[iOS #181](https://github.com/candrikanich/recruiting-compass-ios/issues/181)** — No client-side throttle on login/signup (informational — server already rate-limits).

## Known non-blocking notes

- iOS git history has two real Supabase **anon** keys committed pre-placeholder-stub conversion. Anon keys are designed to be public/client-embedded (RLS is the real gate) — not treated as an incident, but worth rotating opportunistically since it's cheap in Supabase.
- Prior session memory claimed PR #595 was an open "grant-lockdown" follow-up covering this RLS gap — verified during this audit that #595 is **merged** and scoped narrowly to entitlement function grants, not the broader service-role pattern. Memory was stale; corrected here.

## MobSF static scan

A static scan of a Release build in [MobSF](https://github.com/MobSF/Mobile-Security-Framework-MobSF),
run locally in Docker. Nothing is uploaded anywhere: the container listens on `127.0.0.1` only and is
removed afterwards. (MobSF does look up the bundle ID on the public App Store; that's public data.)

Run it before a release whenever an SDK, entitlement or build setting changed:

```bash
scripts/security/mobsf-scan.sh                  # archive an unsigned Release build, then scan it
scripts/security/mobsf-scan.sh path/to/App.ipa  # or scan an existing .ipa
```

- Needs Docker running and `TheRecruitingCompass/Release.xcconfig` (docs/CONFIGURATION.md). The
  archive takes 10–25 minutes; the scan itself takes about a minute.
- The image is pinned by digest in the script. To update MobSF, pull the new image and replace the
  digest.
- Reports go to `~/mobsf-reports/<timestamp>/` (`report.json`, `scorecard.json`, `report.pdf`).
  They quote strings from the binary (the 2026-12-09 report contained the PostHog client key), so
  keep them out of the repo.
- If the scan dies with `Empty reply from server` and the container log shows `oom=true`, the Docker
  VM is out of memory. Local Supabase stacks are the usual cause (`docker stats`). Scan a stripped
  archive (the script's default), never an unstripped `xcodebuild build` product.
- Compare the result against the triage below. Only findings that aren't listed need a look.

### Triage — 2026-12-09 (MobSF 4.7.2, `main` at 27f0a93e + Enhanced Security from ios#779, score 74/100)

0 high, 6 warning, 2 info, 1 hotspot. No real findings.

| Finding | Severity | Verdict | Reason |
|---|---|---|---|
| Insecure APIs (`fopen`, `memcpy`, `sscanf`, `strncpy`, ...) | warning | False positive | Imports from C code in dependencies (Sentry, PostHog's PLCrashReporter). The app is pure Swift. |
| Insecure random (`random`) | warning | False positive | Not called by app code (no `random()`/`srand` in the source); it comes from a dependency. |
| `malloc` instead of `calloc` | warning | False positive | The Swift runtime and C dependencies. Not actionable. |
| `@rpath` set | warning | False positive | Standard for embedded frameworks (`Sentry.framework`). iOS library validation only loads code signed by Apple or the app's own team. |
| Privacy trackers: Sentry | warning | False positive | Crash reporting, declared in `PrivacyInfo.xcprivacy` (CrashData). `sendDefaultPii` is off. |
| Hardcoded secrets (389 strings) | warning | False positive | None are credentials: 256 Swift mangled symbols, 22 build hashes, the rest symbol fragments. Gitleaks covers the source. |
| No code signature / not encrypted | warning (Mach-O) | False positive | Artifacts of the local unsigned build. App Store builds are signed, and the store applies FairPlay encryption. |
| `NSLog` | info | False positive | From dependencies. App code logs through `Logger` with `.private` interpolation. |
| `UIPasteboard` | info | Doubtful | The family code and invite or profile links are copied to the general pasteboard when the user taps Copy, which is the point. An expiry (`setItems(_:options: [.expirationDate: ...])`) would limit exposure; tracked in ios#777. |
| Location permission (hotspot) | hotspot | False positive | When-in-use only, a one-time request to fill in Home Location, with an accurate purpose string. |
| ATS | — | Clean | No ATS findings. |
| Binary protections | — | Clean | PIE, NX, stack canary, ARC, symbols stripped. |
