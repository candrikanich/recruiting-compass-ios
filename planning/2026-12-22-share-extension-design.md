# Share to TRC: v1 design

Status: direction agreed with Chris, waiting on the iPhone test · 2026-12-22 · Platform: iOS only, no server changes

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

## Decided by Chris (2026-12-22)

1. **Shared items stay on the phone that shared them for v1.** A shared family inbox can come later if athletes share
   things that parents end up finishing.
2. **A video link shared by a parent goes on the athlete's profile.** Production access rules on `video_links` already
   allow this: a parent can add a link for a player in the same family, and can't add one under their own ID. Use
   `familyManager.selectedAthlete?.userId`, as `ActionItemVideoLinksSheet` does, and ask which athlete if there are
   several.

**Still open:** where Shared items live. The working assumption is beside "Coach emails", merging the lists later.

## iPhone test: state of the code

A throwaway test extension is on `claude/beautiful-turing-5i89dc`. It shows what Safari hands over and has a "Copy
report" button. It saves nothing, sends nothing and needs no App Group.

- `TheRecruitingCompass/TheRecruitingCompassShare/`: Swift code
- `TheRecruitingCompass/Config/SharePageCapture.js`: reads the page
- `TheRecruitingCompass/Config/Share-Info.plist`: extension settings
- `project.pbxproj`: the new `TheRecruitingCompassShare` target, edited by hand

It compiled without changes in Xcode 27.1 and was installed on an iPhone Duo (iOS 27.4) on 2026-12-22. Don't merge the
test version to `main`.

## iPhone test: results

Gate: at least 8 of the 10 Ryzer pages give a readable name and event date. **So far: 5 of 5 passed, 5 to go.**

| # | Page | Name readable | Event date readable | Notes |
|---|---|---|---|---|
| 1 | Ryzer 344806, GVSU baseball | Yes: "January Prospect Camp" | Yes: Jan 30, 2027 | Register-by date (Jan 29) is labeled separately. Three prices. |
| 2 | Ryzer 335141, Cal State Monterey Bay baseball | Yes: "Prospect Showcase Camp \| January 9th" | Yes: Jan 9, 2027 | Same labels as page 1. One price, written with a fee breakdown. |
| 3 | Ryzer 346606, Oregon baseball | Yes: "Winter Prospect Camp" | Yes: Jan 23-24, 2027, only as "Date: January 23rd - 24th, 2027" in the description | **No `EVENT DATE(S)` label.** The only date in Ryzer's own header is the register-by date (Jan 22). |
| 4 | Ryzer 341521, Ashley Chastain softball | Yes: "MLK Elite Prospect Camp" | Yes: Jan 18, 2027 | Same labels as page 1. The host is a coach's company, and the school is never named outright. |
| 5 | Ryzer 340518, GVSU softball | Yes: "Winter Camp \| January 17th" | Yes: Jan 17, 2027 | The description lists the whole series ("January 10th, 17th, 24th") and a Dec 18 early-price date. |

**What the parser has to handle (from pages 1-5)**
- Ryzer's labels run into the value before them: `Allendale, MIEVENT DATE(S)`, then `Jan 30, 2027GRADES`. Match the
  label text itself (`EVENT DATE(S)`, `REGISTER BY`) and don't expect it to start a line.
- The page title is "View January Prospect Camp Details", so use the heading for the name. The heading leaves out the
  school; the host ("GVSU Baseball Camps") is on the line above it.
- **`EVENT DATE(S)` can be missing.** On page 3 the only date in the header is the deadline, so "exactly one full date on
  the page" would fill in the wrong day. A `REGISTER BY` date must never be used or offered as the event date. Fall back
  to a labeled date in the description.
- Read ordinals and ranges such as "January 23rd - 24th, 2027". The test's "DATE LINES" pattern misses ordinals, so on
  page 3 it listed only the deadline; the event date was in the full text.
- Header text can be all capitals ("JAN 22, 2027 11:59PM CST").
- Trim a date from the end of the name ("| January 9th").
- Ignore the bracketed breakdown in "$180 ($175 + $5 Fees)" when counting prices, or the "one amount" rule never fires.
  With several real prices, as on pages 1 and 3, cost stays blank.
- **When `EVENT DATE(S)` is present, it wins over dates in the description.** Page 5's description lists sister sessions
  on other days, which are separate Ryzer pages.
- Skip "registered before" dates as well as "register by" ones.
- Optional add-ons ("$50 Pitcher Data Add-On") and per-session prices ("$50 per Hour session") are not the camp's cost.
- Prefer a labeled venue or address in the description over the header's city.
