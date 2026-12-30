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
    /// What is worth having before writing to a coach. Advice, so a failed read just leaves it out.
    var readiness: [ReadinessItem] = []
    var isReadinessChecked = true
    var progress: NuxProgress = .empty
    var isProgressLoaded = true
    /// The saved progress couldn't be read, so `progress` says nothing about what is done.
    var progressFailed = false
    /// Steps whose own data couldn't be read: they may already be done.
    var unreadableSteps: Set<NuxChecklistKey> = []
    /// nil until the counts are known. A school or coach added elsewhere closes its step before it is credited.
    var schoolCount: Int?
    var coachCount: Int?
    var countsFailed = false
    var coachSchool: FirstCoachSchool?
    var isParent = false
    /// The athlete being viewed; nil when there is no usable name.
    var athleteFullName: String?
  }

  let items: [NextUpItem]
  let isLoading: Bool
  /// The action items or the grade's tasks couldn't be read.
  let hasListFailure: Bool
  /// Something setup needs couldn't be read, so a step is being held back.
  let hasSetupFailure: Bool
  /// nil once setup was finished more than a day ago, or while what's done is unknown.
  let setup: Setup?

  init(_ input: Input) {
    let firstName = input.athleteFullName?.split(separator: " ").first.map(String.init)
    let steps = NextUpSetupStep.all(
      isParent: input.isParent, athleteName: firstName ?? String(localized: "your athlete"),
      coachSchool: input.coachSchool)
    let open = steps.filter { step in
      switch step.key {
      case _ where input.progress.isItemCompleted(step.key): return false
      case .firstSchool: return (input.schoolCount ?? 0) == 0
      case .firstCoach: return (input.coachCount ?? 0) == 0
      default: return true
      }
    }
    let isHidden = input.progress.checklist.dismissedAt != nil
    var unreadable = input.unreadableSteps
    if input.countsFailed { unreadable.formUnion([.firstSchool, .firstCoach]) }
    if input.progressFailed { unreadable = Set(NuxChecklistKey.allCases) }
    let shownSteps = isHidden ? [] : open.filter { !unreadable.contains($0.key) }

    items = NextUpRanking.rank(
      suggestions: input.suggestions, setup: shownSteps, tasks: input.tasks,
      // Setup can be hidden, or its counts unread, while there is still no coach to write to.
      readiness: (input.coachCount ?? 0) > 0 ? input.readiness : [])

    // The first item is the big button. Waiting for every source keeps it from changing under someone's finger.
    let countsUnknown = input.schoolCount == nil && !input.countsFailed
      && shownSteps.contains { NextUpRanking.coreSetup.contains($0.key) }
    isLoading = input.suggestionsLoad == .loading || input.tasksLoad == .loading
      || !input.isProgressLoaded || !input.isReadinessChecked || countsUnknown
    hasListFailure = input.suggestionsLoad == .failed || input.tasksLoad == .failed
    hasSetupFailure = input.progressFailed || (!isHidden && open.contains { unreadable.contains($0.key) })

    let progress = Setup(doneCount: steps.count - open.count, totalCount: steps.count, isHidden: isHidden)
    let finishedLongAgo = input.progress.checklist.allCompleteAt.map { NuxCompletionTiming.hasExpired($0) } ?? false
    setup = input.progressFailed || (progress.isFinished && finishedLongAgo) ? nil : progress
  }

  var hasFailure: Bool { hasListFailure || hasSetupFailure }

  /// Already asks for a first school, so the empty dashboard needn't ask again.
  var asksForFirstSchool: Bool {
    items.contains { $0.id == "setup:\(NuxChecklistKey.firstSchool.rawValue)" }
  }
}
