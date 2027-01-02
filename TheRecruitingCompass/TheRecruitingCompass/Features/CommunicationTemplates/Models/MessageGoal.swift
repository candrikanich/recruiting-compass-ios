import Foundation

/// The goals an athlete picks from instead of browsing templates, which template each one
/// uses, and which goal to suggest first.
///
/// Ported from web `domain/outreach/goals.ts`. Both run the cases in `message-goal-cases.json`,
/// so change the rules on both or neither.
enum MessageGoal: String, CaseIterable, Sendable {
  case intro, areaCoach, update, invite, thanks, reply
}

/// Library templates, by slug. No `text` means that message is email only.
struct TemplateChoice: Equatable, Sendable {
  let email: String
  var text: String?

  /// Never mixed with other news, so it keeps its own template.
  static let injury = TemplateChoice(email: "update-injury")
  /// Also used for an event the athlete hasn't saved, typed in by hand.
  static let showcase = TemplateChoice(email: "event-showcase")

  static func updateText(isFirstText: Bool) -> String {
    isFirstText ? "text-first" : "text-update"
  }
}

enum ThanksFor: String, CaseIterable, Sendable {
  case event, camp, call, visit

  var templates: TemplateChoice {
    switch self {
    case .event: return TemplateChoice(email: "post-event-followup")
    case .camp: return TemplateChoice(email: "post-camp-thanks")
    case .call: return TemplateChoice(email: "thanks-phone-call", text: "text-post-call")
    case .visit: return TemplateChoice(email: "thanks-visit", text: "text-thanks-visit")
    }
  }
}

enum ReplyKind: String, CaseIterable, Sendable {
  case answer, visit, standing, offerTime, decline

  var templates: TemplateChoice {
    switch self {
    case .answer: return TemplateChoice(email: "reply-first-response")
    case .visit: return TemplateChoice(email: "visit-request")
    case .standing: return TemplateChoice(email: "status-check")
    case .offerTime: return TemplateChoice(email: "decision-request-time")
    case .decline: return TemplateChoice(email: "decision-decline")
    }
  }
}

struct InvitedEvent: Equatable, Sendable {
  let type: EventType
  let schoolId: String?
  let registered: Bool
  /// yyyy-MM-dd; a time after it is ignored.
  let startDate: String
  let endDate: String?

  /// A `nil` event means the whole schedule. A `nil` result means the school's own camp without
  /// a registration: no template is true yet, so ask first.
  /// - Parameter today: yyyy-MM-dd, in the athlete's time zone.
  static func templates(for event: InvitedEvent?, schoolId: String?, today: String) -> TemplateChoice? {
    guard let event else { return TemplateChoice(email: "event-season-schedule") }
    if event.type == .camp, let schoolId, !schoolId.isEmpty, event.schoolId == schoolId {
      return event.registered ? TemplateChoice(email: "event-camp-registered") : nil
    }
    let start = String(event.startDate.prefix(10))
    let end = String((event.endDate ?? event.startDate).prefix(10))
    // The text says "I'm competing today".
    return start <= today && today <= end
      ? TemplateChoice(email: TemplateChoice.showcase.email, text: "text-event-day")
      : .showcase
  }
}

struct CoachContact: Equatable, Sendable {
  let type: InteractionType
  let direction: Direction
  /// The athlete's calendar day, yyyy-MM-dd.
  let date: String

  var isCallOrVisit: Bool {
    switch type {
    case .phoneCall, .virtualMeeting, .inPersonVisit, .unofficialVisit, .officialVisit: return true
    default: return false
    }
  }

  /// Contacts can be logged ahead of time; only ones that have happened count.
  static func past(_ contacts: [CoachContact], today: String) -> [CoachContact] {
    contacts.filter { $0.date <= today }
  }
}

extension MessageGoal {
  struct UpcomingEvent: Equatable, Sendable {
    let type: EventType
    let startDate: String
  }

  static let playing: Set<EventType> = [.showcase, .camp, .tournament, .game]
  private static let thanksDays = 2
  private static let inviteDays = 14

  /// The goal to offer first. The others are always still listed.
  /// - Parameters:
  ///   - today: yyyy-MM-dd, in the athlete's time zone.
  ///   - contacts: Contacts with this coach, newest first.
  ///   - areaCoach: What's known about who recruits the athlete's area at this school.
  static func suggested(
    today: String, contacts: [CoachContact], events: [UpcomingEvent], areaCoach: AreaCoachState? = nil
  ) -> MessageGoal {
    let past = CoachContact.past(contacts, today: today)

    if let met = past.firstIndex(where: \.isCallOrVisit) {
      let wroteSince = past[..<met].contains {
        $0.direction == .outbound && ($0.type == .email || $0.type == .text)
      }
      if !wroteSince, let days = daysBetween(past[met].date, today), days <= thanksDays { return .thanks }
    }
    guard let last = past.first else { return areaCoach == .ask ? .areaCoach : .intro }
    if last.direction == .inbound { return .reply }
    if AreaCoachState.isUnloggedAnswer(areaCoach, contacts: past) { return .reply }

    let playsSoon = events.contains { event in
      guard playing.contains(event.type), let days = daysBetween(today, event.startDate) else { return false }
      return (0...inviteDays).contains(days)
    }
    return playsSoon ? .invite : .update
  }

  /// Whole days from one yyyy-MM-dd to another. Negative when `to` is earlier, nil for a bad date.
  static func daysBetween(_ from: String, _ to: String) -> Int? {
    // One fixed zone, so a clock change between the two days can't add or drop one.
    let style = Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day()
    guard let start = try? style.parse(String(from.prefix(10))),
          let end = try? style.parse(String(to.prefix(10))) else { return nil }
    return Int((end.timeIntervalSince(start) / 86_400).rounded())
  }
}
