import Foundation

/// Context passed when presenting Quick Communication for a coach.
struct QuickCommunicationContext: Identifiable {
  let coach: Coach
  let schoolName: String?
  /// Set when the message is opened from an event.
  var event: EventMessage?

  var id: String { coach.id }
}

/// A message written ahead of an event, so the event and the wording are settled.
struct EventMessage: Equatable, Sendable {
  let eventId: String
  /// What the family knows about this coach's school coming.
  let attendance: SchoolAttendance
}
