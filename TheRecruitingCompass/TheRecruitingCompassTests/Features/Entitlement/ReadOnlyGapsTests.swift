import Supabase
import SwiftUI
import XCTest
@testable import TheRecruitingCompass

private let rlsDenied = PostgrestError(code: "42501", message: "new row violates row-level security policy")

private func plan(_ status: SubscriptionStatus) -> FamilySubscription {
  FamilySubscription(familyUnitId: "fam-1", status: status, source: "test", trialEndsAt: nil, currentPeriodEnd: nil)
}

/// The places that still gave a generic error, or none, on a read-only plan (ios#932).
@MainActor
final class ReadOnlyGapsTests: XCTestCase {
  nonisolated deinit {}

  private let events = MockEventsService()
  private let deadlines = MockDeadlinesService()
  private let auth = MockAuthManager()
  private lazy var family = ParentViewingAthleteFixture.makeFamilyManager(authManager: auth)

  // MARK: Add new school, inside the event form

  private func eventForm() -> CreateEventViewModel {
    let vm = CreateEventViewModel(eventsService: events, userId: "user-1", familyUnitId: "fam-1")
    vm.showAddSchoolModal = true
    vm.newSchoolName = "State"
    vm.newSchoolLocation = "Columbus"
    vm.writeGate.role = { .parent }
    return vm
  }

  private func assertSchoolKept(_ vm: CreateEventViewModel, line: UInt = #line) {
    XCTAssertEqual(vm.errorMessage, WriteGate.subscriptionMessage, line: line)
    XCTAssertTrue(vm.showAddSchoolModal, line: line)
    XCTAssertEqual([vm.newSchoolName, vm.newSchoolLocation], ["State", "Columbus"], line: line)
    XCTAssertFalse(vm.isShowingError, "the sheet shows it; an alert behind the sheet can't", line: line)
  }

  func testEventAddSchool_readOnlyPlan_saysSoAndSendsNothing() async {
    let vm = eventForm()
    vm.writeGate.isReadOnly = { true }
    await vm.saveNewSchool()
    assertSchoolKept(vm)
    XCTAssertEqual(events.createSchoolCallCount, 0)
  }

  func testEventAddSchool_refusedAsThePlanEnds_saysSo() async {
    let vm = eventForm()
    vm.writeGate.cannotWrite = { true }
    events.createSchoolError = rlsDenied
    await vm.saveNewSchool()
    assertSchoolKept(vm)
  }

  func testEventAddSchool_sheetShowsTheMessageItself() async throws {
    let vm = eventForm()
    let screen = try hostScreen(NavigationStack { CreateEventView(viewModel: vm, onEventCreated: { _ in }) })
    defer { screen.isHidden = true }
    await settleScreen()
    vm.errorMessage = WriteGate.subscriptionMessage
    await settleScreen()
    XCTAssertEqual(topAlert(in: screen)?.message, WriteGate.subscriptionMessage)
    XCTAssertFalse(topAlert(in: screen)?.presentingViewController === screen.rootViewController, "over the sheet")
    XCTAssertTrue(vm.showAddSchoolModal, "the sheet is still there")
  }

  // MARK: Add school, inside "log an interaction"

  func testInteractionAddSchoolSheet_readOnlyPlan_showsThePlanNotice() async throws {
    let service = MockEntitlementService()
    service.subscription = plan(.readOnly)
    let store = EntitlementStore(service: service)
    await store.load(familyUnitId: "fam-1")
    let schools = MockSchoolsService()
    schools.stubbedCreatedSchool = .mock(id: "s9", name: "State")
    let vm = AddSchoolViewModel(schoolsService: schools, familyUnitId: "fam-1", userId: "user-1")
    vm.formState.name = "State"

    let screen = try hostScreen(
      InteractionAddSchoolSheet(viewModel: vm, onSchoolCreated: { _ in })
        .environment(store)
        .environment(AuthManager(supabaseManager: MockSupabaseManager(), biometricService: MockBiometricService()))
    )
    defer { screen.isHidden = true }
    await settleScreen()
    _ = await vm.submitSchool()
    await settleScreen()

    XCTAssertEqual(topAlert(in: screen)?.title, WriteGate.noticeTitle)
    XCTAssertEqual(vm.formState.name, "State")
    XCTAssertEqual(schools.createSchoolCallCount, 0)
  }

  // MARK: Deadlines

  private func calendar() async -> CalendarViewModel {
    let noProfile = MockPreferenceService()
    noProfile.errorToThrow = URLError(.notConnectedToInternet)
    deadlines.deadlines = [Deadline(
      id: "d1", userId: "u", familyUnitId: ParentViewingAthleteFixture.familyUnitId, label: "FAFSA",
      deadlineDate: "2099-01-05", category: .financial_aid, schoolId: nil, createdAt: nil, updatedAt: nil)]
    let sut = CalendarViewModel(
      events: EventsListViewModel(
        eventsService: events, familyManager: family, authManager: auth, cache: InMemoryCache()),
      deadlines: DeadlinesListViewModel(
        service: deadlines, familyManager: family, authManager: auth, preferenceService: noProfile),
      stepsService: MockEventStepsService.idle)
    await sut.load()
    sut.events.writeGate.role = { .parent }
    return sut
  }

  /// The plan has ended, the app finds out when it looks, and the server refuses whatever still gets through.
  private func endPlan(_ sut: CalendarViewModel) {
    sut.events.writeGate.cannotWrite = { true }
    deadlines.createError = rlsDenied
    deadlines.updateError = PostgrestError(code: "PGRST116", message: "0 rows")
    deadlines.deleteError = NothingChangedError()
  }

  func testDeadlineSaveRefused_explainsInTheForm() async {
    let sut = await calendar()
    endPlan(sut)
    let added = await sut.deadlines.addDeadline(label: "Visa", date: .now, category: .application)
    XCTAssertFalse(added)
    XCTAssertEqual(sut.deadlines.saveError, WriteGate.subscriptionMessage)
    let updated = await sut.deadlines.updateDeadline(id: "d1", label: "Visa", date: .now, category: .application)
    XCTAssertFalse(updated)
    XCTAssertEqual(sut.deadlines.saveError, WriteGate.subscriptionMessage)
  }

  func testDeadlineSave_onAKnownReadOnlyPlan_sendsNothing() async {
    let sut = await calendar()
    sut.events.writeGate.isReadOnly = { true }
    let added = await sut.deadlines.addDeadline(label: "Visa", date: .now, category: .application)
    XCTAssertFalse(added)
    XCTAssertEqual(sut.deadlines.saveError, WriteGate.subscriptionMessage)
    let updated = await sut.deadlines.updateDeadline(id: "d1", label: "Visa", date: .now, category: .application)
    XCTAssertFalse(updated)
    XCTAssertEqual(sut.deadlines.saveError, WriteGate.subscriptionMessage)
    XCTAssertEqual(deadlines.deadlines.map(\.label), ["FAFSA"])
  }

  func testDeadlineSave_otherFailure_keepsTheGenericLine() async {
    let sut = await calendar()
    deadlines.createError = URLError(.notConnectedToInternet)
    sut.events.writeGate.cannotWrite = { true }
    let added = await sut.deadlines.addDeadline(label: "Visa", date: .now, category: .application)
    XCTAssertFalse(added)
    XCTAssertNil(sut.deadlines.saveError)
  }

  func testDeadlineDeleteRefused_saysThePlanMessage() async {
    let sut = await calendar()
    endPlan(sut)
    await sut.delete(sut.visibleItems[0])
    XCTAssertEqual(sut.actionError, WriteGate.subscriptionMessage)
    XCTAssertEqual(sut.visibleItems.count, 1)
  }

  // MARK: Founding families

  private func gate(on status: SubscriptionStatus?) async -> (WriteGate, MockEntitlementService) {
    let service = MockEntitlementService()
    if let status {
      service.subscription = plan(status)
    } else {
      service.error = URLError(.notConnectedToInternet)
    }
    let store = EntitlementStore(service: service)
    await store.load(familyUnitId: "fam-1")
    let gate = WriteGate()
    gate.attach(to: store, role: { .parent })
    return (gate, service)
  }

  private var nothingMatched: [any Error] {
    [NothingChangedError(), PostgrestError(code: "PGRST116", message: "0 rows")]
  }

  func testFoundingFamily_goneItemAndFailedReRead_isNotToldReadOnly() async {
    for error in nothingMatched + [rlsDenied] {
      let (gate, service) = await gate(on: .founding)
      service.error = URLError(.notConnectedToInternet)
      let message = await gate.explanation(for: error)
      XCTAssertNil(message, "\(error)")
    }
  }

  func testPlanNeverRead_goneItem_isNotCalledReadOnly() async {
    for error in nothingMatched {
      let (gate, _) = await gate(on: nil)
      let message = await gate.explanation(for: error)
      XCTAssertNil(message, "\(error)")
    }
  }

  func testKnownReadOnlyPlan_failedReRead_stillHidesNothingItKnows() async {
    let (gate, _) = await gate(on: .readOnly)
    let message = await gate.explanation(for: NothingChangedError())
    XCTAssertEqual(message, WriteGate.subscriptionMessage)
  }
}

// MARK: - Hosting

extension XCTestCase {
  @MainActor
  func hostScreen(_ view: some View) throws -> UIWindow {
    let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
    let window = UIWindow(windowScene: scene)
    window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
    window.rootViewController = UIHostingController(rootView: view)
    window.makeKeyAndVisible()
    return window
  }

  @MainActor
  func settleScreen() async {
    try? await Task.sleep(for: .milliseconds(1200))
  }

  @MainActor
  func topAlert(in window: UIWindow) -> UIAlertController? {
    var top = window.rootViewController
    while let next = top?.presentedViewController { top = next }
    return top as? UIAlertController
  }
}
