import Foundation

/// Where the family is with an event. Mirrors web `utils/eventTypes.ts`.
enum EventStatus: Equatable, Sendable {
  case attended, registered, considering, notRegistered

  var label: String {
    switch self {
    case .attended: return String(localized: "Attended")
    case .registered: return String(localized: "Registered")
    case .considering: return String(localized: "Considering")
    case .notRegistered: return String(localized: "Not registered")
    }
  }
}

extension EventType {
  /// Events a family signs up and often pays for, so there's a decision to make first.
  static let signUpTypes: Set<EventType> = [.showcase, .camp, .tournament]
}

extension FullEvent {
  func isOver(today: String) -> Bool { String((endDate ?? startDate).prefix(10)) < today }

  /// - Parameter today: "yyyy-MM-dd" in the viewer's time zone.
  func status(today: String = DateFormatting.dateOnlyString(from: Date())) -> EventStatus {
    if attended { return .attended }
    if registered { return .registered }
    let canSignUp = EventType(rawValue: type).map(EventType.signUpTypes.contains) ?? false
    return canSignUp && !isOver(today: today) ? .considering : .notRegistered
  }
}
