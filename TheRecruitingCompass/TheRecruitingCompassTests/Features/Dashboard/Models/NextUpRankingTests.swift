import XCTest
@testable import TheRecruitingCompass

private struct NextUpFixture: Decodable {
  let cases: [NextUpFixtureCase]
}

private struct NextUpFixtureItem: Decodable {
  let id: String
  let urgency: String
  let action_type: String
}

private struct NextUpFixtureCase: Decodable {
  let name: String
  let suggestions: [NextUpFixtureItem]
  let setup: [String]
  let tasks: [String]
  let readiness: [String]?
  let expected: [String]
}

/// Runs the same cases as the web's `nextUp.spec.ts`, so both platforms rank one family the same way.
final class NextUpRankingTests: XCTestCase {
  nonisolated deinit {}

  func test_sharedCases_rankAsOnWeb() throws {
    let url = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: "next-up-cases", withExtension: "json"),
      "next-up-cases.json missing from the test bundle")
    let cases = try JSONDecoder().decode(NextUpFixture.self, from: Data(contentsOf: url)).cases
    XCTAssertGreaterThan(cases.count, 5)
    let steps = NextUpSetupStep.all(isParent: false, athleteName: "Sam")
    let ready = OutreachReadiness.items(.init(films: []))

    for testCase in cases {
      let ranked = NextUpRanking.rank(
        suggestions: testCase.suggestions.map { .next($0.id, urgency: $0.urgency, action: $0.action_type) },
        setup: steps.filter { testCase.setup.contains($0.key.rawValue) },
        tasks: testCase.tasks.map(WhatMattersItem.next),
        readiness: (testCase.readiness ?? []).compactMap { key in ready.first { $0.key.rawValue == key } })
      XCTAssertEqual(ranked.map(\.id), testCase.expected, testCase.name)
    }
  }

  func test_unknownUrgency_ranksWithLow_neverDropped() {
    let ranked = NextUpRanking.rank(
      suggestions: [.next("x", urgency: "someday")], setup: [], tasks: [.next("t")])
    XCTAssertEqual(ranked.map(\.id), ["task:t", "suggestion:x"])
  }

  func test_everySuggestion_leadsToWhereItIsDone() {
    func check(_ suggestion: Suggestion, _ destination: NextUpDestination, _ label: String) {
      XCTAssertEqual(NextUpItem(suggestion).destination, destination)
      XCTAssertEqual(NextUpItem(suggestion).action, label)
    }
    check(.next("a", action: "add_school"), .addSchool, "Add school")
    check(.next("b", action: "add_video"), .videoLinks, "Add video")
    check(.next("c", action: "update_video"), .videoLinks, "Update video")
    check(.next("d", action: "log_interaction"), .logInteraction, "Log interaction")
    check(.next("e", action: "log_interaction", rule: "ncaa-registration"), .timeline, "Open timeline")
    check(.next("f", action: "log_interaction", rule: "showcase-attendance"), .events, "Open events")
  }

  func test_everySetupStep_andTask_leadsToWhereItIsDone() {
    let expected: [NuxChecklistKey: NextUpDestination] = [
      .sport: .settings, .firstSchool: .addSchool, .academics: .settings, .firstCoach: .addCoach(schoolId: nil),
      .inviteFamily: .settings, .profile80: .settings, .previewTemplate: .coaches, .checkTimeline: .timeline
    ]
    for step in NextUpSetupStep.all(isParent: false, athleteName: "") {
      XCTAssertEqual(NextUpItem(step).destination, expected[step.key], step.key.rawValue)
    }
    XCTAssertEqual(NextUpItem(WhatMattersItem.next("t")).destination, .task(id: "t"))
  }

  func test_readiness_saysWhyAndLeadsToWhereItIsDone() {
    let metric = NextUpItem(OutreachReadiness.metric([], notApplicable: []))
    XCTAssertEqual(metric.title, "Before you write to a coach: a metric with its source and date")
    XCTAssertEqual(metric.why, "Add one number, with where it came from and when.")
    XCTAssertEqual(metric.destination, .metrics)
    XCTAssertEqual(NextUpItem(OutreachReadiness.video([], notApplicable: [])).destination, .videoLinks)
  }
}

final class NextUpContentTests: XCTestCase {
  nonisolated deinit {}

  private func ids(_ input: NextUpContent.Input) -> [String] { NextUpContent(input).items.map(\.id) }

  func test_newPlayer_startsWithSchoolThenCoachThenTheGradesTask() {
    let input = NextUpContent.Input(tasks: [.next("t1")], schoolCount: 0, coachCount: 0)
    XCTAssertEqual(ids(input).prefix(3), ["setup:first_school", "setup:first_coach", "task:t1"])
    XCTAssertTrue(NextUpContent(input).asksForFirstSchool)
  }

  func test_schoolAddedElsewhere_neverAsksForAFirstOne() {
    let input = NextUpContent.Input(schoolCount: 2, coachCount: 0)
    XCTAssertFalse(NextUpContent(input).asksForFirstSchool)
    XCTAssertEqual(NextUpContent(input).setup?.doneCount, 1)
  }

  func test_waitsForEverySource_soTheMainButtonCannotSwap() {
    XCTAssertTrue(NextUpContent(.init(suggestionsLoad: .loading, schoolCount: 0)).isLoading)
    XCTAssertTrue(NextUpContent(.init(tasksLoad: .loading, schoolCount: 0)).isLoading)
    XCTAssertTrue(NextUpContent(.init(isProgressLoaded: false, schoolCount: 0)).isLoading)
    XCTAssertTrue(NextUpContent(.init(schoolCount: nil)).isLoading, "a first school may already exist")
    XCTAssertFalse(NextUpContent(.init(schoolCount: nil, countsFailed: true)).isLoading, "never waits forever")
    XCTAssertFalse(NextUpContent(.init(schoolCount: 0)).isLoading)
  }

  func test_readiness_waitsForACoach_evenWithSetupHidden() {
    var progress = NuxProgress.empty
    progress.checklist.dismissedAt = Date()
    var input = NextUpContent.Input(
      readiness: [OutreachReadiness.metric([], notApplicable: [])], progress: progress, schoolCount: 1, coachCount: 0)
    XCTAssertEqual(ids(input), [])
    input.coachCount = 1
    XCTAssertEqual(ids(input), ["readiness:metric"])
    input.isReadinessChecked = false
    XCTAssertTrue(NextUpContent(input).isLoading)
  }

  func test_oneFailedSource_keepsTheOthersItemsAndSaysSo() {
    let content = NextUpContent(.init(suggestionsLoad: .failed, tasks: [.next("t1")], schoolCount: 1, coachCount: 1))
    XCTAssertTrue(content.hasFailure)
    XCTAssertFalse(content.isLoading)
    XCTAssertEqual(content.items.first?.id, "task:t1")
  }

  func test_hiddenSetup_dropsItsStepsButKeepsTheCount() {
    var progress = NuxProgress.empty
    progress.completeItem(.sport)
    progress.checklist.dismissedAt = Date()
    let content = NextUpContent(.init(tasks: [.next("t1")], progress: progress, schoolCount: 0, coachCount: 0))
    XCTAssertEqual(content.items.map(\.id), ["task:t1"])
    XCTAssertEqual(content.setup, .init(doneCount: 1, totalCount: 8, isHidden: true))
  }

  func test_finishedSetup_saysSoForADayThenNothing() {
    var progress = NuxProgress.empty
    NuxChecklistKey.allCases.forEach { progress.completeItem($0) }
    progress.checklist.allCompleteAt = Date()
    XCTAssertEqual(NextUpContent(.init(progress: progress)).setup?.isFinished, true)
    progress.checklist.allCompleteAt = Date(timeIntervalSinceNow: -25 * 3600)
    XCTAssertNil(NextUpContent(.init(progress: progress)).setup)
  }

  func test_parent_seesTheAthletesName_orAPlainFallback() {
    let named = NextUpContent(.init(schoolCount: 1, coachCount: 1, isParent: true, athleteFullName: "Sam Rivera"))
    XCTAssertEqual(named.items.first?.title, "Set Sam's sport")
    let unnamed = NextUpContent(.init(schoolCount: 1, coachCount: 1, isParent: true))
    XCTAssertEqual(unnamed.items.first?.title, "Set your athlete's sport")
  }
}

extension Suggestion {
  static func next(
    _ id: String, urgency: String = "medium", action: String = "log_interaction", rule: String = "interaction-gap"
  ) -> Suggestion {
    Suggestion(
      id: id, ruleType: rule, message: "Message \(id)", urgency: UrgencyLevel(rawValue: urgency) ?? .unknown,
      actionType: action, relatedSchoolId: nil, dismissed: false, completed: false, pendingSurface: nil,
      surfacedAt: nil)
  }
}

extension WhatMattersItem {
  static func next(_ id: String) -> WhatMattersItem {
    WhatMattersItem(
      taskId: id, title: "Task \(id)", whyItMatters: "Because", category: "academics", priority: 1, isRequired: true)
  }
}
