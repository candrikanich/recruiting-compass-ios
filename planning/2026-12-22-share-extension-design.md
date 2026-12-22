# Share to TRC: v1 design

Status: draft for Chris to review · 2026-12-22 · Platform: iOS only, no server changes expected (see decision 3)

## Why

Families find camps in Safari, then retype the name, dates, place, cost and link into TRC. Film links and PDFs also
have to be carried over by hand. With v1, they tap Share → Recruiting Compass, and later finish a mostly filled-in form
in the app.

**Success:** Chris shares a real camp page from Safari, opens the app, and saves a correct event without typing its
name, date or link.

## Scope

| Shared item | Becomes | Review form |
|---|---|---|
| Web page | Event | `CreateEventView`, prefilled |
| Hudl, YouTube or Vimeo link | Video link | Existing video link form, prefilled |
| PDF | Document | `DocumentUploadSheet`, with the file attached |

**Not in v1:** screenshots (planned for v2), texts and DMs, email text, contacts, X posts, creating schools or coaches,
and server-side page fetching.

**Must never happen:**
- A record is created without the user confirming it.
- A guessed date is presented as fact.
- One user's shared items show up in another user's account.
- Page text leaves the phone. Only the fields the user saves are sent.

## What the page test showed (2026-12-22)

I loaded 20 camp and showcase pages found by web search, in a phone-sized headless browser on a cloud machine. This is
a small sample, mostly baseball and soccer.

| Result | Pages |
|---|---|
| Blocked (HTTP 403) | 6, all Ryzer |
| Bot check, sign-in wall, or list with no dates | 3 (Baylor, Nebraska Wesleyan, a Perfect Game group page) |
| Loaded with event details | 11 |

For the 11 that loaded:
- **All 11 had an event date in the visible text.** None used schema.org `Event` markup, so we have to read the text.
- **Taking the first full date is wrong too often.** It was right on 7. On 3 it picked up a game schedule or the
  article's publish date (Notre Dame, LSU, Kentucky). One page contradicts itself: NSC says "November 11, 2027 -
  November 12, 2026".
- **Several pages list more than one event**, such as separate winter and spring sessions.
- **Dollar amounts are noisy.** Pages mix fees with discounts, deposits and gate prices.
- **Some details are hidden in collapsed sections**, such as the cost on UW-Whitewater's page.

**What this means**
1. **Read the page on the phone.** Fetching from a server would likely be refused by Ryzer, which was the most common
   registration host in the search results. CWRU's page was also empty without a browser.
2. **Fill a field only when the page labels it clearly.** Otherwise offer the dates found as choices.
3. **Ryzer is still unproven.** It has to be tested from a real iPhone before we build the rest (step 1 below).

## How it works

### In the share sheet
- Shows what was detected ("Event", "Video link" or "Document"), an editable title, and **Save**. The type can be changed.
- There is no school picker, because the extension has no access to family data. The school is chosen during review.
- Saving takes no network call and no login. It writes the item to a folder shared with the app (an App Group).
- If nobody is signed in, it says to open the app and sign in, and saves nothing.

### In the app
- A **Shared items** list appears next to "Coach emails", with a count. The dashboard shows a card while any are waiting.
- Tapping an item opens the matching form. Saving the form removes the item; the user can also discard it.
- Items stay on that phone until reviewed. Once saved, the event, video or document is visible as usual.

### Reading a page
- The extension only captures: URL, page title, headings, visible text (size-capped), links and any JSON-LD.
- The app does the parsing, in a pure `SharedPageParser` that can be tested with saved text.
- Safari can pass page content to the extension. Other browsers usually pass only a link, which still gets saved, with
  the name and URL filled in when available.

| Field | Rule |
|---|---|
| Name | Main heading, else page title with the site name removed |
| Link | The shared URL |
| Date | Filled only if exactly one future date (or range) sits by a heading or a label such as "Date" or "When". Dates near "deadline", "posted", "refund" or "born" are skipped. A conflicting range is never filled. |
| Several dates | Shown as "Dates on this page" buttons, and the user picks one |
| Cost | Filled only beside "Cost", "Fee" or "Price", when there is one amount |
| Location | Filled only from a clear label or a full street address |
| Type | Camp or showcase from keywords in the name, else blank |
| Source | Existing `web_search` value |

**Existing trap:** `CreateEventData.startDate` defaults to today. If no date is found, a prefilled form would quietly
offer today's date as the camp date. Shared events must start with `startDate = nil` and a visibly empty date field.

## Technical shape

- **New target:** `TheRecruitingCompassShare`, bundle ID `com.chrisandrikanich.TheRecruitingCompass.Share`, iOS 18.0.
  It needs no Supabase, PostHog or RevenueCat, which keeps it small; extensions have tight memory limits.
- **App Group:** `group.com.chrisandrikanich.TheRecruitingCompass`, added to both targets.
- **Shared code:** only the item model and `SharedItemStore`, compiled into both targets.
- **Storage:** one JSON file per item, plus the PDF copied by file rather than loaded into memory.
- **Accounts:** the app writes the signed-in user's ID to the App Group and clears it at sign-out. Each item is stamped
  with that ID, and the app shows only the current user's items. Sign-out deletes them through `UserScopedStateReset`.
- **Prefill:** `CreateEventView` and its view model get an optional initial `CreateEventData`. Existing callers don't change.
- **Read-only plans:** the review forms already use `writeGated`, so items can be captured but not saved as records.
- **Off switch:** a new `share_inbox` feature key, copied to the App Group so the extension can honor it too.
- **Accepted types:** web URLs, web pages and PDFs only, so TRC doesn't appear when sharing a photo.
- **Release:** the new target must carry the same `MARKETING_VERSION`, since Fastlane fails if they differ. The App
  Group must also be registered with Apple for Xcode Cloud signing.

## Build order

1. **iPhone test.** Bare extension target that shows the captured text. Share 10 Ryzer pages and 5 others from Safari.
   **Continue only if at least 8 of the 10 Ryzer pages give a readable name and date.** If not, v1 becomes link-only
   events plus video links and PDFs, and we decide whether that's worth shipping.
2. **Storage and the Shared items list**, including sign-out and account switching.
3. **Video links and PDFs**, which need no parsing.
4. **Events**, with the parser tested against the text captured in step 1.
5. **Discovery:** a tip after someone creates an event with a link by hand, a Help article and a What's New entry.

Every step needs Xcode and step 1 needs an iPhone, so none of it can be verified in a cloud session.

## Measuring it

Count items shared, reviewed and discarded, by type, and which event fields were edited before saving. No URLs, titles
or page text go to analytics.

## Decisions for Chris

1. **Is a per-phone list OK for v1?** I recommended a shared family inbox earlier. That needs a server table and
   endpoints, and sharing the login with the extension if items should appear right away. I'd start per-phone and add
   the family inbox if athletes share things that parents end up finishing.
2. **Where should Shared items live?** My pick is beside "Coach emails" for v1, merging the two lists later.
3. **Whose profile gets a video link shared by a parent?** The dashboard's video link sheet saves under the signed-in
   user (`DashboardViewModel.actingUserId`), so a parent's shared link would land under the parent. My pick is to save
   it to the athlete, asking which one if there are several. First check that the `video_links` access rules allow a
   parent to do that; if they don't, this needs a server change or v1 limits video links to athletes.
