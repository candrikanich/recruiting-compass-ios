# Global search (#836): plan

Approved by Chris on 2026-12-18. Decisions:

> **Changed 2026-12-19 (Chris):** the phone tab bar is back to Dashboard, Schools, Coaches, Interactions, More. On compact widths search opens as a sheet from a Dashboard header button (web also keeps search in its header). The iPad sidebar keeps its Search item. The tab-bar and Interactions-in-More points below no longer apply.

- Search schools, coaches, interactions and events. No metrics (web drops metrics too, tracked in a web issue).
- Phone tab bar: Dashboard, Schools, Coaches, Search, More. Interactions moves to the top of More's Recruiting group on phone widths. The iPad sidebar keeps Interactions in the main group.
- Recent searches stay on the device. No server saved searches on iOS.
- No feature flag.

## Design
1. **Search tab** (`Tab(role: .search)`, iOS 18+): a `RootTab.search` case. On iPad it is the sidebar's search item.
2. **Interactions on phone widths**: `MoreMenuSection.interactions` row; the list runs embedded in More's stack, with detail and add pushed as `MorePath.interaction(_)`. Push taps and `switchTab(.interactions)` route into More on compact and to the tab in the sidebar. `RootTab.adapted` carries the selection across a size change.
3. **GlobalSearchService** (protocol + Supabase impl), web-matching columns, limit 20 per type:
   - schools: name, location, city, state; `family_unit_id`; ordered by name
   - coaches: first/last name, email, phone, every word must match; `family_unit_id`
   - interactions: subject, content; `family_unit_id`; newest first
   - events: name, location, city, description; same `user_id` scope as the Events list (events.family_unit_id is nullable)
   - Query text is stripped of PostgREST filter syntax (`, ( ) * % \\ "`) before it goes into `or()`.
4. **GlobalSearchViewModel**: 300 ms debounce, scope chips (All, Schools, Coaches, Interactions, Events), types queried concurrently, a stale-response guard, per-type failure (a failed type shows an error, never "no results").
5. **Results**: grouped by type, tap routes through `SidebarRoute` to the record's own tab or More stack.
6. **Recents**: `RecentSearchList.global`, recorded on submit and on opening a result; shown when the field is empty.

## Verification
- Unit tests: query sanitizer, view model (debounce/stale guard, per-type failure vs empty, scope), routing (`SidebarRoute` for each hit type), `RootTab.adapted` for Interactions and Search, recents.
- build-for-testing, the affected test classes through run-ios-tests.sh, SwiftLint.
- Chris: on-device check on iPhone, iPhone Duo and iPad.

## Out of scope
- "Show all" into a pre-filtered list (each list would need prefilter plumbing). Search shows up to 20 per type.
- Full-text RPC (`search_schools_fts` is not family-scoped).

## Unresolved
- None blocking. Revisit "Show all" if 20 per type proves short.
