import Foundation

/// Context passed when presenting Quick Communication for a coach.
struct QuickCommunicationContext: Identifiable {
  let coach: Coach
  let schoolName: String?
  /// Set when the message is opened from an event.
  var event: EventMessage?
  /// The Email or Text button that opened it, if one did.
  var channel: QuickCommunicationViewModel.SendChannel?

  var id: String { coach.id }
}

/// A message opened from an event, so the event and the wording are settled.
struct EventMessage: Equatable, Sendable {
  enum Purpose: Equatable, Sendable {
    /// Written ahead, with what the family knows about this coach's school coming.
    case invite(SchoolAttendance)
    /// Written after meeting the coach there.
    case thanks(ThanksFor)
  }

  let eventId: String
  let purpose: Purpose
}
