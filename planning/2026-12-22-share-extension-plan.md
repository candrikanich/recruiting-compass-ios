# Share to TRC: plan for steps 2-5

Approved by Chris 2026-12-22. Design and page test results: `2026-12-22-share-extension-design.md`.

The app side is built first and the share extension last, so nobody sees a share option that leads nowhere.

| Step | What gets built | How it's checked |
|---|---|---|
| 2a. App Group | `group.com.chrisandrikanich.TheRecruitingCompass`: Apple registration, entitlement, a signed Xcode Cloud archive. **Owned by #916**, which needs the same setup. | Cloud archive succeeds |
| 2b. Storage and list | `SharedItemStore`, the Shared items list, More row, Home card, `share_inbox` switch, deletion with a warning when the user signs out | Unit tests for sign-out, account switching and the switch |
| 3. Videos and PDFs | Prefilled `AddEditVideoLinkView` and `DocumentUploadSheet`; ask which athlete if there are several | Unit and UI tests with stand-in services; the real save moved to step 5 (Chris, 2026-12-22) |
| 4. Events | `SharedPageParser`, prefilled `CreateEventView`, a visible "Choose a date" state. Builds on PR #919 (merged), which rewrote the form. | Tests based on all 15 page reports; the real save moved to step 5 (Chris, 2026-12-22) |
| 5. Extension and launch | Real extension target, tip, Help article, What's New, usage counts, privacy manifest and App Store metadata check | Full run on an iPhone, including saving a video link, a PDF and a camp event to a real account as a parent and as an athlete. Must pass before anything ships. |

## Rules for every step

- Nothing is created until the user confirms it. A guessed date is never shown as fact.
- Items are stamped with the user who shared them and shown only to that user.
- Page text never leaves the phone or reaches analytics.
- Every target keeps the same `MARKETING_VERSION`.
- The repo is public. Test pages use made-up staff names and emails; the original reports stay outside the repo.
- Email-to-Events (#557-#559) also prefills the event form, so step 4's prefill should serve both.

## Until step 5

The Shared items row, card and sign-out warning stay hidden until the app contains the share extension
(`SharedItemsInbox.isShipped` looks for it in the app bundle), so 2b-4 can merge without changing what users see.

## Depends on other work

- **App Group (2a): done.** #920 merged on 2026-12-23, and Xcode Cloud archived and signed it (`bd058a5d`).
- **Face ID lock (`fix/face-id-lock-cold-start`):** `authManager.user` is already set while the app is locked. Recording
  the owner then is fine, but anything that opens or shows a shared item from the app root must wait for unlock.

## Unresolved

- `DocumentDetailViewModel.handleAuthErrorIfNeeded` signs out on any document error whose text contains "401", "jwt" or
  "unauthorized". Shared items now survive that, but the sign-out itself may still be a surprise.

## Step 5 notes

- **Tests:** what the extension saves and refuses is in `Core/SharedItems/ShareFormModel.swift`, compiled into both
  targets so the app's unit tests reach it. The extension folder holds only the screen and the reading of attachments.
- **Which things can be shared:** a custom rule in the extension's `Info.plist`, because Apple's simple keys can't say
  "PDFs but no other files".
- **Its name in the share sheet is "myCompass"**, the app's Home Screen name, whatever the extension calls itself. Help,
  the tip and the empty list say that, and What's New should too.
- **PDFs open in Safari can't be saved directly.** With a page script in the extension, Safari sends only the script's
  result, never the file (checked in the iOS 18.6 simulator). The extension says to save the PDF to Files and share it
  from there. Downloading it ourselves would need a network call and fail behind a login.
- **What's New and release notes** are written with the release that carries this. Draft: "Share it here: on a camp page
  or video, or a PDF in Files or Mail, tap Share, then myCompass. Review it in the app to add it."
- **Off switch:** the app writes the last `share_inbox` answer to the App Group. The extension then says it's
  unavailable; it still appears in the share sheet.
- **Usage counts:** `shared_item_received`, `_saved` and `_discarded` send the type, plus the names of the event fields
  the user changed. The extension sends nothing, so an item is counted when the app first lists it.
- **Privacy manifest and App Privacy label:** no change. The extension makes no network calls and uses none of the APIs
  that need a declared reason. What a user saves is already covered by the existing entries.

## Settled since

- **Sign-outs the user didn't choose** (expired session, failed Face ID) keep waiting items on the phone, hidden, until
  the same person signs back in. They are deleted if someone else signs in. Decided by Chris on 2026-12-22.
- **Apple registration:** `com.chrisandrikanich.TheRecruitingCompass.Share` is registered with App Groups turned on (Chris
  approved it on 2026-12-23). That didn't link a group: Xcode Cloud build 363 failed at export with "Automatic signing
  cannot update your registered bundle identifier to enable App Groups". The group was then linked by hand on Apple's
  developer site (Identifiers > the App ID > App Groups > Configure), and build 365 (`5cd1467d`) signed and reached
  TestFlight.
- **For every new extension:** link its App Group by hand there before merging. Apple's API can turn App Groups on, but
  it can't choose the group or show which one is linked.
- **Release:** sharing ships in 1.0.12. Decided by Chris on 2026-12-23, after #954 merged ahead of the cut.
- **Cancelled camps:** the date is left blank and only offered. Refund-policy wording such as "refunded if camp is
  cancelled" doesn't count. Decided by Chris on 2026-12-23.
- **`January 10: Session 1. January 20: Session 2` beside a label for January 10** still fills in January 10. Decided by
  Chris on 2026-12-23.
