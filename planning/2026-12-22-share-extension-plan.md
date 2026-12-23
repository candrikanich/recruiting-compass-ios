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

- **App Group (2a):** not started in #916. It waits for Chris to add the widget target in Xcode, so it has no date.
  Steps 2b-4 can be built and unit tested without it; step 5 can't.
- **Face ID lock (`fix/face-id-lock-cold-start`):** `authManager.user` is already set while the app is locked. Recording
  the owner then is fine, but anything that opens or shows a shared item from the app root must wait for unlock.

## Unresolved

- 2b and #916 each declare the App Group name. Whichever merges second should use the first one's constant.
- `DocumentDetailViewModel.handleAuthErrorIfNeeded` signs out on any document error whose text contains "401", "jwt" or
  "unauthorized". Shared items now survive that, but the sign-out itself may still be a surprise.

## Settled since

- **Sign-outs the user didn't choose** (expired session, failed Face ID) keep waiting items on the phone, hidden, until
  the same person signs back in. They are deleted if someone else signs in. Decided by Chris on 2026-12-22.
