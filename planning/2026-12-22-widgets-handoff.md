# Handoff: Home Screen widgets (#24)

Written 2026-12-22 for a local Claude Code session on the Mac. No widget code exists yet.

## Start here

1. Read #24 (shared approach, privacy, decisions), then #916. The issues are the source of truth; this file adds code pointers.
2. Look at the layouts: https://claude.ai/artifact/HorhcmneF8E6hsHPKcaJL1 (private to Chris; drawn at 150%).
3. Build #916 on its own branch and PR. #917 and #918 wait for it.

Ignore Phase 7 of `2026-09-25-ios26-modernization-plan.md`: its "Next deadline" v1 and shared-Keychain approach were replaced.

## Decided, don't reopen

- Players first. v1 is Next up, coach follow-ups, then recruiting period.
- The app writes a snapshot to an App Group; widgets only read it. No session, tokens, emails or phone numbers in it.
- Parents see "Next up for {athlete}" with no email or text buttons.
- Next up holds outreach steps during a recruiting shutdown. That is a shared web and iOS ranking change with **no issue yet**, not widget logic. It doesn't block #916.

## Needs Chris

- **#916:** add the extension target in Xcode, and approve the App Group and signing for the app and extension (automatic signing). Xcode Cloud needs the same capability.
- **#918, before it is built:** what to show for football (FBS or FCS), or when gender isn't set for a sport with separate calendars. Suggested: a choice in the widget's own settings.
- Whether to file the shutdown-hold issue here and its twin in `recruiting-compass-web`.

## Code pointers

Paths are under `TheRecruitingCompass/TheRecruitingCompass/`. Line numbers are as of `07fc720`.

- **Next up is assembled in a view.** `Features/Dashboard/Views/DashboardView.swift:493` builds `NextUpContent`, which calls `NextUpRanking.rank`. The snapshot writer needs that same result, so move the assembly somewhere both can use. Don't rank twice, and don't write while content is loading or a read failed.
- **Follow-ups:** `Features/Dashboard/ViewModels/DashboardViewModel.swift:705` calls `CoachFollowup.stale`.
- **Sign-out has more than one path.** `Core/Services/AuthManager.swift` has `logout()` and `clearSession()`. Both must clear the snapshot and reload widgets.
- **Links:** `TheRecruitingCompassApp.swift:264` calls `DeepLinkHandler.parse`. `DeepLinkRoute` covers only password reset, invites and guardian claims. The custom scheme is `recruiting-compass://`.
- **Recruiting period:** `currentPeriod` is a static function on `RecruitingCalendarWidget`. Overlaps mean the stored end date is often wrong to show; #918 has worked dates to test against.
- **Fonts:** Barlow is registered in both `Config/Info.plist` and `Config/Info-Release.plist`. The extension needs its own registration, or it silently falls back to the system font.
- **Existing tests to extend:** `NextUpRankingTests`, `CoachFollowupTests`, `RecruitingCalendarTests`, `RecruitingCalendarWidgetTests`, `DeepLinkHandlerTests`.

## Suggested order for #916

1. Move Next up assembly out of the view, with tests and no visible change.
2. Snapshot model, writer and clearing, with tests.
3. Deep-link routes, with tests, including a cold start.
4. Extension target, App Group and fonts (Chris in Xcode).
5. Small and medium layouts, then the empty, signed-out and old-snapshot states.
6. Real-device check, security review, then PR.

Steps 1 to 3 don't need the new target, so they can start before Chris is at the Mac. Follow the simulator rules in `CLAUDE.md`: run tests only through `scripts/run-ios-tests.sh`.
