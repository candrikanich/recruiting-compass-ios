# Platform parity ledger

The web app and the iOS app are one product, so a feature normally ships on both. This page lists the exceptions: what
is on one platform on purpose, and what is missing with nobody having decided yet. It covers both repos and lives only
here.

**Not for:** bugs, work in progress, or a gap we've agreed to close. Those are GitHub issues, linked to a twin in the
other repo. Containers that differ but hold the same content (a sheet on iOS, a modal on web) don't need a row either.

## How to use it

- **Before reporting a gap,** check here. A row under "On purpose" is not a gap.
- **When something ships on one platform on purpose,** add a row in the same PR, with the reason and a link to where it
  was decided. Without a decision, it's a gap: file an issue instead.
- **When a decision changes,** edit or delete the row. Git keeps the history.

Issue numbers are `ios#` for `recruiting-compass-ios` and `web#` for `recruiting-compass-web`.

## On purpose

| Feature | On | Why | What the other platform does | Decided in |
|---|---|---|---|---|
| Home Screen widgets: Next up, coach follow-ups, recruiting period | iOS | Widgets are an iPhone and iPad feature | The same information is in the web app | ios#24, ios#916, ios#917, ios#918 (not released yet) |
| Sharing links and PDFs into the app from other apps | iOS | Uses the iOS share sheet | People add the link or file in the usual form | `planning/2026-12-22-share-extension-design.md` (not released yet) |
| Face ID and Touch ID sign-in, haptics | iOS | Uses the device's hardware | Ordinary sign-in | `planning/platform-parity-plan.md`, scope |
| Dark mode | iOS | Web is light-only by design | Always light | web#1796, ios#66 |
| Admin tools | Web | Built for a desktop, and only staff use them | None | web repo: `docs/superpowers/specs/2026-08-16-admin-subdomain-design.md` |
| The public athlete profile that coaches open (`/p/...`) | Web | Coaches open it from a link, without the app | iOS edits, publishes and shares it | `docs/superpowers/specs/2026-08-10-ios-public-profile-design.md` |
| Where saved searches live | Both, differently | iOS saves them per list | Web saves them on its Search page | ios#751 |

## Not decided

Missing on one platform, with no open issue. They were in the August parity plan (ios#79), which was closed because
separate issues would replace it; these never got one. Checked in the code of both apps on 2026-12-23. For each: build
it (file an issue and delete the row), or leave it out (move it up, with the reason).

| Feature | On | Missing from |
|---|---|---|
| Recommendation letters: tracking requests, status and deadlines | Web | iOS |
| Reports page: one date range across schools, coaches and interactions | Web | iOS, which exports each list separately |
| School map on the dashboard | Web | iOS, which only has a map on each school |
| Contact frequency on the dashboard | Web | iOS |
| Public profile as a PDF | iOS | Web |
