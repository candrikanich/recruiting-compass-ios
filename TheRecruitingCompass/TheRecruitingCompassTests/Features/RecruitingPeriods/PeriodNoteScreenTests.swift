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
    XCTAssertEqual(Set(asked.all), ["s1", ParentViewingAthleteFixture.athleteUserId], "never the parent")
  }

  /// Opened from an event the message starts on its form, not the goal list, and carries the note there.
  func test_writingFromAnEvent_showsTheNoteOnTheForm() async {
    let goalsTests = MessageGoalsViewModelTests()
    // Named as synchronous, or an async test would pick XCTestCase's async pair and skip the fixtures.
    let (prepare, restore): (() -> Void, () -> Void) = (goalsTests.setUp, goalsTests.tearDown)
    prepare()
    defer { restore() }
    let event = EventMessage(eventId: "e1", purpose: .thanks(.event))
    let coach = Coach(
      id: "c1", firstName: "Sam", lastName: "Smith", email: "s@x.com", phone: nil, position: "Head coach",
      schoolId: "s1", createdAt: "", updatedAt: "")
    let goals = await goalsTests.makeGoals(
      events: [goalsTests.event("e1", "2999-06-01", schoolId: "s1")], event: event)
    XCTAssertTrue(goals.isReady && !goals.loadFailed)
    let window = host(
      QuickCommunicationView(
        context: QuickCommunicationContext(coach: coach, schoolName: "Example State University", event: event),
        goals: goals)
      .environment(NuxProgressManager.shared)
      .environment(\.periodNoteService, service(day: "2026-12-25")))
    defer { window.isHidden = true }
    window.frame.size.height = 6000

    let labels = await reachable(in: window) { $0.contains { $0.contains("can't call, text or email you back") } }

    XCTAssertTrue(labels.contains { $0.contains("back through Dec 27, 2026.") }, "\(labels)")
  }

  /// Choosing another school on an event reads that school, and its note replaces nothing with something.
  func test_changingTheEventsSchool_readsTheNewOne() async throws {
    let window = host(SchoolSwitchingSheet().environment(\.periodNoteService, service(day: "2026-12-29")))
    defer { window.isHidden = true }
    window.frame.size.height = 6000
    let before = await reachable(in: window) { $0.contains("Switch school") }
    XCTAssertFalse(before.contains { $0.contains("dead period") }, "\(before)")

    let button = try XCTUnwrap(
      VoiceOverProbe.focusableElements(in: window).first { $0.accessibilityLabel == "Switch school" })
    XCTAssertTrue(button.accessibilityActivate())

    let labels = await reachable(in: window) { $0.contains { $0.contains("dead period") } }
    XCTAssertTrue(labels.contains { $0.contains("This school has a dead period from Jan 7 to Jan 10.") }, "\(labels)")
  }

  // A camp from Jan 3 starts in a quiet period and runs into the Jan 7 dead period on its fifth day, so each
  // screen shows the note only if the end date reaches it.

  func test_eventScreen_readsAMultiDayEventToItsEnd() async {
    let events = MockEventsService()
    events.stubbedFetchedEvent = FullEvent(
      id: "e1", name: "Demo Camp", type: "camp", schoolId: "s1", location: nil, address: nil, city: nil, state: nil,
      startDate: "2027-01-03", startTime: nil, endDate: "2027-01-08", endTime: nil, checkinTime: nil, url: nil,
      description: nil, eventSource: nil, cost: nil, registered: false, attended: false, performanceNotes: nil,
      userId: "athlete", createdAt: "2026-11-01T00:00:00Z", coachesPresent: nil, updatedAt: "2026-11-01T00:00:00Z")
    await assertDeadPeriodNote(on: NavigationStack {
      EventDetailView(
        eventId: "e1", eventsService: events, stepsService: MockEventStepsService(), familyManager: family,
        authManager: mockAuth)
    })
  }

  func test_editSheet_readsAMultiDayEventToItsEnd() async {
    let editData = EditEventData(type: .camp, startDate: "2027-01-03", endDate: "2027-01-08", schoolId: "s1")
    await assertDeadPeriodNote(on: EditEventSheet(
      editData: .constant(editData), schoolNames: nil, isSaving: false, onSave: {}, onCancel: {}))
  }

  func test_addForm_readsAMultiDayEventToItsEnd() async {
    var data = CreateEventData()
    data.type = .camp
    data.name = "Demo Camp"
    data.startDate = DateFormatting.parseDateOnly("2027-01-03")
    data.endDate = DateFormatting.parseDateOnly("2027-01-08")
    data.schoolId = "s1"
    // No family, so the form reads no schools.
    let form = CreateEventViewModel(
      eventsService: MockEventsService(), userId: "athlete", familyUnitId: "", draft: EventDraft(data: data))
    await assertDeadPeriodNote(on: NavigationStack { CreateEventView(viewModel: form, onEventCreated: { _ in }) })
  }

  private func assertDeadPeriodNote(
    on screen: some View, file: StaticString = #filePath, line: UInt = #line
  ) async {
    let window = host(screen.environment(\.periodNoteService, service(day: "2026-12-29")))
    defer { window.isHidden = true }
    window.frame.size.height = 6000

    let labels = await reachable(in: window) { $0.contains { $0.contains("dead period from Jan 7") } }

    XCTAssertTrue(
      labels.contains { $0.contains("This school has a dead period from Jan 7 to Jan 10.") }, "\(labels)",
      file: file, line: line)
  }

  /// School "s1" is Division I; any other is Division III.
  private func service(day: String) -> PeriodNoteService {
    let now = DateFormatting.parseDateOnly(day) ?? .now
    return PeriodNoteService(
      athleteDetails: { _ in
        var details = PlayerDetails.default
        details.primarySport = "Baseball"
        return details
      },
      schoolDivision: { $0 == "s1" ? "D1" : "D3" },
      now: { now },
      athleteSource: .athlete(userId: "athlete"))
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

private struct SchoolSwitchingSheet: View {
  @State private var editData = EditEventData(type: .camp, startDate: "2027-01-08", schoolId: "s2")

  var body: some View {
    VStack {
      Button("Switch school") { editData.schoolId = "s1" }
      EditEventSheet(editData: $editData, schoolNames: nil, isSaving: false, onSave: {}, onCancel: {})
    }
  }
}

private final class ReadIds: @unchecked Sendable {
  private let lock = NSLock()
  private var ids: [String] = []

  var all: [String] { lock.withLock { ids } }

  func add(_ id: String) { lock.withLock { ids.append(id) } }
}
