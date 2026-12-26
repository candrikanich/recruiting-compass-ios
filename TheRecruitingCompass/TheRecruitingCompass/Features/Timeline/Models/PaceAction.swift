import Foundation

/// The one thing to do about the pace label: whatever the weakest part of the pace is about. Ties go to coach
/// conversations, the part that goes stale by itself. Mirrors web's `getPaceAction`; both run the same test cases.
enum PaceAction: Equatable {
  case logConversation, contactCoach, finishTask

  init(for breakdown: StatusScoreBreakdown?) {
    guard let breakdown else {
      self = .logConversation
      return
    }
    let conversations = breakdown.interactionFrequencyScore
    let reach = breakdown.coachInterestScore
    let tasks = breakdown.taskCompletionRate
    if conversations <= reach, conversations <= tasks {
      self = .logConversation
    } else if reach <= tasks {
      self = .contactCoach
    } else {
      self = .finishTask
    }
  }

  var text: String {
    switch self {
    case .logConversation: return String(localized: "Log a coach conversation")
    case .contactCoach: return String(localized: "Contact a coach at another school")
    case .finishTask: return String(localized: "Finish a task for this year")
    }
  }
}
