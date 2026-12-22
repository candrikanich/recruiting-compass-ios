import SwiftUI

enum AppTab: Int {
  case dashboard = 0
  case schools = 1
  case coaches = 2
  case interactions = 3
  case more = 4

  /// Analytics screen name; matches `AppDestination.rawValue` so iPhone and iPad views line up.
  var screenName: String {
    switch self {
    case .dashboard: return "dashboard"
    case .schools: return "schools"
    case .coaches: return "coaches"
    case .interactions: return "interactions"
    case .more: return "more"
    }
  }
}

private struct SwitchTabKey: EnvironmentKey {
  static let defaultValue: (AppTab) -> Void = { _ in }
}

extension EnvironmentValues {
  var switchTab: (AppTab) -> Void {
    get { self[SwitchTabKey.self] }
    set { self[SwitchTabKey.self] = newValue }
  }
}

/// Switches to the Coaches tab and pre-filters the list to a single school.
/// Used by "Manage Coaches" / "See all" from a school detail page, avoiding a
/// nested NavigationStack from pushing the tab-root CoachesListView inline.
private struct FilterCoachesBySchoolKey: EnvironmentKey {
  static let defaultValue: (String) -> Void = { _ in }
}

extension EnvironmentValues {
  var filterCoachesBySchool: (String) -> Void {
    get { self[FilterCoachesBySchoolKey.self] }
    set { self[FilterCoachesBySchoolKey.self] = newValue }
  }
}

/// Switches to the More tab and drills into a specific section (e.g. Timeline),
/// which otherwise isn't reachable from other tabs.
private struct OpenMoreSectionKey: EnvironmentKey {
  static let defaultValue: (MoreMenuSection) -> Void = { _ in }
}

extension EnvironmentValues {
  var openMoreSection: (MoreMenuSection) -> Void {
    get { self[OpenMoreSectionKey.self] }
    set { self[OpenMoreSectionKey.self] = newValue }
  }
}

/// Opens Calendar showing only events or only deadlines.
private struct OpenCalendarKey: EnvironmentKey {
  static let defaultValue: (CalendarFilter) -> Void = { _ in }
}

extension EnvironmentValues {
  var openCalendar: (CalendarFilter) -> Void {
    get { self[OpenCalendarKey.self] }
    set { self[OpenCalendarKey.self] = newValue }
  }
}
