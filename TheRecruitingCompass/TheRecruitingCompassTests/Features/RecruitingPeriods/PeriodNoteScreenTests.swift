import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// ios#1061: the note on the real event screen, and the explainer's answers, read the way VoiceOver would.
final class PeriodNoteScreenTests: SkeletonScreenTestCase {
  nonisolated deinit {}

  func test_eventScreen_showsTheNoteForItsSchoolAndTheAthlete() async {
    let events = MockEventsService()
    events.stubbedFetchedEvent = .mock(type: "camp", startDate: "2027-01-08", schoolId: "s1")
    let now = DateFormatting.parseDateOnly("2026-12-29") ?? .now
    let asked = ReadIds()
    let service = PeriodNoteService(
      athleteDetails: { userId in
        asked.add(userId)
        var details = PlayerDetails.default
        details.primarySport = "Baseball"
        return details
      },
      schoolDivision: { schoolId in
        asked.add(schoolId)
        return "D1"
      },
      now: { now })
    let window = host(
      NavigationStack {
        EventDetailView(
          eventId: "e1", eventsService: events, stepsService: MockEventStepsService(), familyManager: family,
          authManager: mockAuth)
      }.environment(\.periodNoteService, service))
    defer { window.isHidden = true }
    window.frame.size.height = 6000

    let labels = await reachable(in: window) { $0.contains { $0.contains("dead period from Jan 7") } }

    XCTAssertTrue(labels.contains { $0.contains("This school has a dead period from Jan 7 to Jan 10.") }, "\(labels)")
    XCTAssertTrue(labels.contains("See what each period means"), "\(labels)")
    XCTAssertTrue(asked.all.contains("s1"), "\(asked.all)")
  }

  func test_theExplainersGrid_readsEveryCellWithItsPeriodAndActivity() async {
    let window = host(NavigationStack {
      HelpSectionDetailView(section: .recruitingPeriods)
    }.environment(\.horizontalSizeClass, .regular))
    defer { window.isHidden = true }
    window.frame = CGRect(x: 0, y: 0, width: 744, height: 4000)

    let labels = await reachable(in: window) { $0.contains("Dead period. Call, text, email or DM you: Yes") }

    for type in HelpRecruitingPeriodsContent.periodTypes {
      let rule = RecruitingRules.rule(for: type)
      for activity in CoachActivity.allCases {
        let expected = "\(rule.label). \(activity.label): \(rule.allows.contains(activity) ? "Yes" : "No")"
        XCTAssertEqual(labels.filter { $0 == expected }.count, 1, expected)
      }
    }
    XCTAssertTrue(labels.contains("What coaches can do in each period"), "\(labels)")
  }

  func test_theExplainer_hasADefinitionForEachPeriod_andTheCatches() async {
    let window = host(NavigationStack { HelpSectionDetailView(section: .recruitingPeriods) })
    defer { window.isHidden = true }
    window.frame.size.height = 8000

    let labels = await reachable(in: window) { $0.contains(PeriodCardContent.disclaimer) }
    let text = labels.joined(separator: "\n")

    XCTAssertEqual(HelpRecruitingPeriodsContent.periodTypes.count, PeriodType.allCases.count)
    for type in PeriodType.allCases {
      let rule = RecruitingRules.rule(for: type)
      XCTAssertTrue(labels.contains(rule.label), "\(rule.label): \(text)")
      XCTAssertTrue(labels.contains(rule.definition), "\(rule.definition): \(text)")
    }
    for division in [Division.d3, .naia, .juco] {
      XCTAssertTrue(labels.contains(RecruitingRules.divisionNote(division)), "\(division): \(text)")
    }
    XCTAssertTrue(text.contains("Signing can change things."), text)
    XCTAssertTrue(labels.contains("NCAA Guide for the College-Bound Student-Athlete, page 24"), text)
    XCTAssertTrue(labels.contains("Last verified Dec 30, 2026"), text)
    XCTAssertFalse(labels.contains("What coaches can do in each period"), "the grid is for a wide screen")
  }

  /// A wide screen at an accessibility text size gets the list, which can't cut anything off.
  func test_theExplainer_dropsTheGridAtAccessibilitySizes() async {
    let window = host(NavigationStack {
      HelpSectionDetailView(section: .recruitingPeriods)
    }
    .environment(\.horizontalSizeClass, .regular)
    .environment(\.dynamicTypeSize, .accessibility1))
    defer { window.isHidden = true }
    window.frame = CGRect(x: 0, y: 0, width: 744, height: 12_000)

    let labels = await reachable(in: window) { $0.contains(PeriodCardContent.disclaimer) }

    XCTAssertFalse(labels.contains("What coaches can do in each period"), "\(labels)")
    XCTAssertTrue(labels.contains("Dead period. Call, text, email or DM you: Yes"), "\(labels)")
  }
}

private final class ReadIds: @unchecked Sendable {
  private let lock = NSLock()
  private var ids: [String] = []

  var all: [String] { lock.withLock { ids } }

  func add(_ id: String) { lock.withLock { ids.append(id) } }
}
