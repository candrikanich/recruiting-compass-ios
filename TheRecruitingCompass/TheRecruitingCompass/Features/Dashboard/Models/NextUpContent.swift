import Foundation

/// Everything the "Next up" list shows, decided (and tested) outside the view.
struct NextUpContent {
  struct Setup: Equatable {
    let doneCount: Int
    let totalCount: Int
    let isHidden: Bool

    var isFinished: Bool { doneCount == totalCount }
  }

  /// What each source knows so far.
  struct Input {
    var suggestions: [Suggestion] = []
    var suggestionsLoad: DashboardWidgetLoad = .loaded
    var tasks: [WhatMattersItem] = []
    var tasksLoad: DashboardWidgetLoad = .loaded
    var progress: NuxProgress = .empty
    var isProgressLoaded = true
    /// nil until the counts are known. A school or coach added elsewhere closes its step before it is credited.
    var schoolCount: Int?
    var coachCount: Int?
    var countsFailed = false
    var isParent = false
    /// The athlete being viewed; nil when there is no usable name.
    var athleteFullName: String?
  }

  let items: [NextUpItem]
  let isLoading: Bool
  let hasFailure: Bool
  /// nil once setup was finished more than a day ago: nothing left to say about it.
  let setup: Setup?

  init(_ input: Input) {
    let firstName = input.athleteFullName?.split(separator: " ").first.map(String.init)
    let steps = NextUpSetupStep.all(
      isParent: input.isParent, athleteName: firstName ?? String(localized: "your athlete"))
    let open = steps.filter { step in
      switch step.key {
      case _ where input.progress.isItemCompleted(step.key): return false
      case .firstSchool: return (input.schoolCount ?? 0) == 0
      case .firstCoach: return (input.coachCount ?? 0) == 0
      default: return true
      }
    }
    let isHidden = input.progress.checklist.dismissedAt != nil
    let shownSteps = isHidden ? [] : open

    items = NextUpRanking.rank(suggestions: input.suggestions, setup: shownSteps, tasks: input.tasks)

    // The first item is the big button. Waiting for every source keeps it from changing under someone's finger.
    let countsUnknown = input.schoolCount == nil && !input.countsFailed
      && shownSteps.contains { NextUpRanking.coreSetup.contains($0.key) }
    isLoading = input.suggestionsLoad == .loading || input.tasksLoad == .loading
      || !input.isProgressLoaded || countsUnknown
    hasFailure = input.suggestionsLoad == .failed || input.tasksLoad == .failed

    let progress = Setup(doneCount: steps.count - open.count, totalCount: steps.count, isHidden: isHidden)
    let finishedLongAgo = input.progress.checklist.allCompleteAt.map { NuxCompletionTiming.hasExpired($0) } ?? false
    setup = progress.isFinished && finishedLongAgo ? nil : progress
  }

  /// Already asks for a first school, so the empty dashboard needn't ask again.
  var asksForFirstSchool: Bool {
    items.contains { $0.id == "setup:\(NuxChecklistKey.firstSchool.rawValue)" }
  }
}
