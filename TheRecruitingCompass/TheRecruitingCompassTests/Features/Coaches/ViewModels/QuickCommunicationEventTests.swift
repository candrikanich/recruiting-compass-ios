import XCTest
@testable import TheRecruitingCompass

/// Templates about one event: the athlete picks it, its details fill in, and a missing
/// event name holds the send. Cases match web `useQuickCommunication.missingInfo.spec.ts`.
@MainActor
final class QuickCommunicationEventTests: XCTestCase {
  nonisolated deinit {}

  private static func event(_ id: String, _ start: String, end: String? = nil) -> EventLite {
    EventLite(name: id, startDate: start, endDate: end, location: "Grand Park",
              city: "Westfield", state: "IN", url: nil, id: id)
  }

  private func makeVM(events: [EventLite], loaded: Bool = true) async -> QuickCommunicationViewModel {
    let registry = [
      TemplateVariableDef(key: "eventName", label: "Event name", category: "event",
                          sourceType: .column, sourcePath: "column:events.name"),
      TemplateVariableDef(key: "visitDate", label: "Visit date", category: "event",
                          sourceType: .column, sourcePath: "column:events.start_date"),
      TemplateVariableDef(key: "filmLink", label: "Which film?", category: "authored", sourceType: .authored)
    ]
    let vm = QuickCommunicationViewModel(
      coach: Coach(id: "c1", firstName: "Sam", lastName: "Smith", email: "s@x.com", phone: nil,
                   position: "Head coach", schoolId: "s1", createdAt: "", updatedAt: ""),
      schoolName: "Duke University",
      templatesService: EventStubTemplates(),
      templateVariablesService: EventStubRegistry(defs: registry),
      contextService: EventStubContext(events: events, loaded: loaded),
      schoolsService: MockSchoolsService())
    await vm.loadResolverInputs()
    vm.selectTemplate(CommunicationTemplate(
      id: "t1", userId: "", name: "Camp", type: .email,
      body: "I registered[[eventName| for {{eventName}}]][[visitDate| on {{visitDate}}]].",
      variables: nil, createdAt: "", updatedAt: "", requiredVariables: ["eventName"]))
    return vm
  }

  func test_missingEvent_staysVisible_andHoldsSend() async {
    let vm = await makeVM(events: [])
    XCTAssertEqual(vm.effectiveBody, "I registered for {{eventName}}.")
    XCTAssertEqual(vm.missingRequiredNames, ["Event name"])
    XCTAssertTrue(vm.isSendBlocked)
  }

  func test_pickedEvent_fillsDetails_andReleasesSend() async {
    let vm = await makeVM(events: [Self.event("Elite Camp", "2020-07-18")])
    vm.selectEvent("Elite Camp")
    XCTAssertEqual(vm.cleanBody, "I registered for Elite Camp on Jul 18.")
    XCTAssertFalse(vm.isSendBlocked)
    XCTAssertFalse(vm.hasMissingInfo)
  }

  func test_unrelatedEdit_stillNeedsTheEvent_thenFillsIt() async {
    let vm = await makeVM(events: [Self.event("Elite Camp", "2020-07-18")])
    vm.editedBody = vm.effectiveBody + " See you there!"
    XCTAssertTrue(vm.isSendBlocked)
    XCTAssertEqual(vm.missingInfoFields.map(\.id), ["eventName"])
    vm.selectEvent("Elite Camp")
    XCTAssertEqual(vm.cleanBody, "I registered for Elite Camp. See you there!")
    XCTAssertFalse(vm.isSendBlocked)
  }

  func test_rewordingTheEventAway_releasesSend() async {
    let vm = await makeVM(events: [])
    vm.editedBody = "I registered for your camp."
    XCTAssertFalse(vm.isSendBlocked)
  }

  func test_switchingEvents_movesEditedTextToTheNewOne() async {
    let vm = await makeVM(events: [
      Self.event("Elite Camp", "2020-07-18"), Self.event("Fall Camp", "2020-10-02")])
    vm.selectEvent("Elite Camp")
    vm.editedBody = vm.effectiveBody + " See you there!"
    vm.selectEvent("Fall Camp")
    XCTAssertEqual(vm.cleanBody, "I registered for Fall Camp on Oct 2. See you there!")
  }

  func test_switchingEvents_forgetsTypedDetails_keepsOtherAnswers() async {
    let vm = await makeVM(events: [Self.event("Elite Camp", "2020-07-18")])
    vm.authoredValues = ["eventLocation": "Akron, OH", "programNote": "Keep me"]
    vm.selectEvent("Elite Camp")
    XCTAssertEqual(vm.authoredValues, ["programNote": "Keep me"])
  }

  func test_switchingEvents_dropsTheFilmPickedForTheEventBefore() async {
    let vm = await makeVM(events: [
      Self.event("Elite Camp", "2020-07-18"), Self.event("Fall Camp", "2020-10-02")])
    vm.selectTemplate(CommunicationTemplate(
      id: "t2", userId: "", name: "After", type: .email,
      body: "Following up on {{eventName}}.\nEvent film: {{filmLink}}",
      variables: nil, createdAt: "", updatedAt: "", requiredVariables: ["eventName"]))
    vm.selectEvent("Elite Camp")
    vm.authoredValues["filmLink"] = "https://example.com/a"
    vm.editedBody = vm.effectiveBody + " Thanks!"
    XCTAssertTrue(vm.effectiveBody.contains("https://example.com/a"))
    vm.selectEvent("Fall Camp")
    XCTAssertNil(vm.authoredValues["filmLink"])
    XCTAssertEqual(vm.effectiveBody, "Following up on Fall Camp.\nEvent film: {{filmLink}} Thanks!")
  }

  func test_swapEventDetails_replacesWholePhrases_andLeavesTheNextEventAlone() {
    let source = "At [[eventName|the {{eventName}}]][[eventDates|, {{eventDates}}]].\n"
      + "Roster: {{rosterLink}}\nNext event: {{nextEventName}}"
    let out = TemplateResolver.swapEventDetails(
      in: "At the Elite Camp, Jul 1. Elite Camp again, not Jul 18.\nRoster: https://a.example\nNext event: Elite Camp",
      source: source,
      before: ["eventName": "Elite Camp", "eventDates": "Jul 1",
               "rosterLink": "https://a.example", "nextEventName": "Elite Camp"],
      after: ["eventName": "Elite Camp II", "nextEventName": "Elite Camp"])
    XCTAssertEqual(out, "At the Elite Camp II. Elite Camp II again, not Jul 18.\n"
      + "Roster: {{rosterLink}}\nNext event: Elite Camp")
  }

  func test_typedEventName_isAccepted() async {
    let vm = await makeVM(events: [])
    vm.seedStarters(isParent: false)
    XCTAssertEqual(vm.blankRequiredFields(isParent: false).map(\.id), ["eventName"])
    vm.authoredValues["eventName"] = "Fall Camp"
    XCTAssertEqual(vm.cleanBody, "I registered for Fall Camp.")
    XCTAssertFalse(vm.isSendBlocked)
  }

  func test_pickingAnEventAfterTheStep_dropsItsRows() async {
    let vm = await makeVM(events: [Self.event("Elite Camp", "2020-07-18")])
    vm.seedStarters(isParent: false)
    vm.selectEvent("Elite Camp")
    vm.seedStarters(isParent: false)
    XCTAssertTrue(vm.missingInfoFields.isEmpty)
  }

  func test_failedLoad_isReported() async {
    let vm = await makeVM(events: [], loaded: false)
    XCTAssertTrue(vm.eventsFailed)
  }

  func test_choices_upcomingSoonestFirst_pastLatestFirst() async {
    let vm = await makeVM(events: [
      Self.event("later", "2999-02-01"), Self.event("old", "2019-01-01"),
      Self.event("soon", "2999-01-01"), Self.event("recent", "2020-01-01")])
    XCTAssertTrue(vm.usesEvent)
    XCTAssertEqual(vm.upcomingEvents.map(\.name), ["soon", "later"])
    XCTAssertEqual(vm.pastEvents.map(\.name), ["recent", "old"])
  }

  func test_newTemplate_clearsThePickedEvent() async {
    let vm = await makeVM(events: [Self.event("Elite Camp", "2020-07-18")])
    vm.selectEvent("Elite Camp")
    vm.selectTemplate(nil)
    XCTAssertNil(vm.selectedEventId)
  }

  func test_eventDetailValues_neverInventAndFillGapsFromTyping() {
    let values = TemplateComputed.eventDetailValues(
      EventLite(name: "Camp", startDate: "2027-07-18", endDate: "2027-07-19",
                location: nil, city: nil, state: nil, url: nil),
      typed: ["eventName": "Other", "eventLocation": "Akron, OH"],
      now: Date(timeIntervalSince1970: 1_814_443_200)) // Jul 1, 2027, 12:00 UTC
    XCTAssertEqual(values, ["eventName": "Camp", "eventDates": "Jul 18–Jul 19",
                            "visitDate": "Jul 18", "eventLocation": "Akron, OH"])
  }
}

private struct EventStubTemplates: CommunicationTemplatesServicing {
  func fetchTemplates() async throws -> [CommunicationTemplate] { [] }
  func fetchAssembledMessages() async throws -> [String: AssembledMessage] { [:] }
  func createTemplate(formData: TemplateFormData) async throws -> CommunicationTemplate { fatalError() }
  func updateTemplate(id: String, formData: TemplateFormData) async throws -> CommunicationTemplate { fatalError() }
  func deleteTemplate(id: String) async throws {}
}

private struct EventStubRegistry: TemplateVariablesServicing {
  let defs: [TemplateVariableDef]
  func fetchRegistry() async throws -> [TemplateVariableDef] { defs }
}

private struct EventStubContext: TemplateContextProviding {
  /// Fixed, so the dates below don't change with the calendar.
  static let today = Date(timeIntervalSince1970: 1_596_283_200) // Aug 1, 2020, 12:00 UTC
  let events: [EventLite]
  let loaded: Bool
  func buildContext(coach: Coach, school: School?, athleteUserId: String?,
                    authored: [String: String], now: Date) async -> ResolverContext {
    var context = ResolverContext(tables: [:], prefs: [:], authored: authored,
                                  derived: [:], metrics: [], events: events, now: Self.today)
    context.eventsLoaded = loaded
    return context
  }
}
