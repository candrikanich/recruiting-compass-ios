import Foundation

/// What a new event form opens with when its details came from somewhere else. Nothing is saved until the user taps
/// Create.
struct EventDraft: Equatable {
  /// `startDate` is nil unless the source stated it clearly, so the form asks instead of offering today.
  var data: CreateEventData
  /// Dates to pick from when it isn't clear which one is right.
  var dateChoices: [EventDateChoice] = []
}

struct EventDateChoice: Equatable, Identifiable {
  let start: Date
  /// Nil for a single day.
  let end: Date?
  /// The words near the date, to tell the choices apart.
  let context: String

  var id: String { "\(start.timeIntervalSince1970)/\(end?.timeIntervalSince1970 ?? 0)" }
}
