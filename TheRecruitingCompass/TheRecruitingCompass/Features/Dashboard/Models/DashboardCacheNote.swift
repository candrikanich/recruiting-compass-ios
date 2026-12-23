import Foundation

/// What Home says while the dashboard on screen is the saved one.
struct DashboardCacheNote: Equatable, Sendable {
  let savedAt: Date
  var refreshFailed = false

  func text(now: Date = .now) -> String {
    if refreshFailed { return String(localized: "Couldn't refresh. Showing your last view.") }
    // The relative format reads "now" or "in 0 seconds" here, which after "Updated" is not a sentence.
    guard now.timeIntervalSince(savedAt) >= 60 else { return String(localized: "Updated just now") }
    let formatter = RelativeDateTimeFormatter()
    formatter.unitsStyle = .full
    return String(localized: "Updated \(formatter.localizedString(for: savedAt, relativeTo: now))")
  }
}
