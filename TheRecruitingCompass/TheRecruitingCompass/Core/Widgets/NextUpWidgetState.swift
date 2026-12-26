import Foundation

/// What the Next up widget shows at one moment, decided (and tested) outside the extension.
enum NextUpWidgetState: Equatable {
  case step(WidgetSnapshot.Step, then: String?, viewer: WidgetSnapshot.Viewer)
  case caughtUp(viewer: WidgetSnapshot.Viewer)
  case signedOut
  /// The step may no longer be true. `daysOld` is nil when nothing was saved.
  case needsRefresh(daysOld: Int?)

  static let lifetimeInDays = 7
  private static let day: TimeInterval = 86_400
  private static let timelineLink = URL(string: "recruiting-compass://next-up/timeline")

  init(_ snapshot: WidgetSnapshot?, now: Date) {
    switch snapshot {
    case nil:
      self = .needsRefresh(daysOld: nil)
    case .signedOut:
      self = .signedOut
    case .nextUp(let nextUp):
      let daysOld = Int(now.timeIntervalSince(nextUp.updatedAt) / Self.day)
      if daysOld >= Self.lifetimeInDays {
        self = .needsRefresh(daysOld: daysOld)
      } else if let step = nextUp.step {
        self = .step(step, then: nextUp.then, viewer: nextUp.viewer)
      } else {
        self = .caughtUp(viewer: nextUp.viewer)
      }
    }
  }

  /// When what is drawn has to change without the app being opened: once it goes out of date, then daily so
  /// "Updated 8 days ago" stays true. nil when only the app can change it.
  static func nextChange(for snapshot: WidgetSnapshot?, after now: Date) -> Date? {
    guard case .nextUp(let nextUp) = snapshot else { return nil }
    let daysOld = Int(now.timeIntervalSince(nextUp.updatedAt) / day)
    return nextUp.updatedAt.addingTimeInterval(Double(max(lifetimeInDays, daysOld + 1)) * day)
  }

  /// nil only opens the app.
  var link: URL? {
    switch self {
    case .step(let step, _, _): step.link
    case .caughtUp: Self.timelineLink
    case .signedOut, .needsRefresh: nil
    }
  }

  var heading: String {
    switch self {
    case .step(_, _, .parent(let name)), .caughtUp(.parent(let name)):
      String(localized: "Next up for \(name ?? String(localized: "your athlete"))")
    default:
      String(localized: "Next up")
    }
  }

  /// The big line and the small one under it, when there is no step to show.
  var message: (title: String, detail: String)? {
    switch self {
    case .step:
      nil
    case .caughtUp:
      (String(localized: "You're all caught up"), String(localized: "Open timeline"))
    case .signedOut:
      (String(localized: "Sign in to see your next step"), String(localized: "Open app"))
    case .needsRefresh(let daysOld):
      (String(localized: "Open the app to refresh"),
       daysOld.map { String(localized: "Updated \($0) days ago") } ?? String(localized: "Open app"))
    }
  }
}
