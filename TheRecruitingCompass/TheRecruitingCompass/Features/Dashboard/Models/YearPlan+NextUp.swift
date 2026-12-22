import Foundation

extension PaceAction {
  /// Where Home sends it: the same places Next up's own items go.
  var nextUpDestination: NextUpDestination {
    switch self {
    case .logConversation: return .logInteraction
    case .contactCoach: return .coaches
    case .finishTask: return .timeline
    }
  }
}

extension NuxProgressManager {
  /// Needs the saved answer: while it loads, or if it can't be read, someone may already have closed it.
  var showsYearPlanIntro: Bool {
    isLoaded && !didLoadFail && progress.dismissals[YearPlanIntro.promptKey] == nil
  }
}
