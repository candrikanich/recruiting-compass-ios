import XCTest
@testable import TheRecruitingCompass

@MainActor
final class ProfileInboxViewModelTests: XCTestCase {
  private var service: StubInboxService!
  private var viewModel: ProfileInboxViewModel!

  override func setUp() async throws {
    service = StubInboxService()
    viewModel = ProfileInboxViewModel(service: service)
  }

  private let pending = InboxFixtures.lead(id: "p", status: .pending)
  private let resolved = InboxFixtures.lead(id: "r", status: .resolved, interactionId: "i1")
  private let dismissed = InboxFixtures.lead(id: "d", status: .dismissed)

  func test_load_showsLeadsAndCounts() async {
    service.onFetch = { _ in InboxFixtures.inbox([self.pending, self.resolved], interest: 2, contact: 5) }

    await viewModel.load(familyUnitId: "f1")

    XCTAssertEqual(viewModel.state, .loaded)
    XCTAssertEqual(viewModel.leads.map(\.id), ["p", "r"])
    XCTAssertEqual(viewModel.counts.interestThisMonth, 2)
    XCTAssertEqual(viewModel.counts.contactThisMonth, 5)
    XCTAssertEqual(service.fetchedFamilies, ["f1"])
  }

  func test_openFilterHidesDismissedAndAllShowsEverything() async {
    service.onFetch = { _ in InboxFixtures.inbox([self.pending, self.resolved, self.dismissed]) }
    await viewModel.load(familyUnitId: "f1")

    XCTAssertEqual(viewModel.filter, .open)
    XCTAssertEqual(viewModel.visibleLeads.map(\.id), ["p", "r"])
    viewModel.filter = .all
    XCTAssertEqual(viewModel.visibleLeads.map(\.id), ["p", "r", "d"])
  }

  func test_loadFailure_isFailedWithNoStaleList_andRetryRecovers() async {
    service.onFetch = { _ in InboxFixtures.inbox([self.pending]) }
    await viewModel.load(familyUnitId: "f1")
    service.onFetch = { _ in throw InboxTestError() }
    await viewModel.load(familyUnitId: "f1")

    XCTAssertEqual(viewModel.state, .failed)
    XCTAssertTrue(viewModel.leads.isEmpty, "a failed load must not leave the old list showing as current")
    XCTAssertEqual(viewModel.counts, .zero)

    service.onFetch = { _ in InboxFixtures.inbox([self.pending]) }
    await viewModel.retry()
    XCTAssertEqual(viewModel.state, .loaded)
    XCTAssertEqual(viewModel.leads.map(\.id), ["p"])
  }

  func test_noFamily_failsWithoutAnyRequest() async {
    await viewModel.load(familyUnitId: nil)
    XCTAssertEqual(viewModel.state, .failed)
    XCTAssertTrue(service.fetchedFamilies.isEmpty)

    await viewModel.load(familyUnitId: "  ")
    XCTAssertTrue(service.fetchedFamilies.isEmpty, "a blank family id must never be sent")
  }

  func test_dismiss_success_refetchesAndLeadLeavesOpenList() async {
    var leads = [pending]
    service.onFetch = { _ in InboxFixtures.inbox(leads) }
    await viewModel.load(familyUnitId: "f1")
    leads = [InboxFixtures.lead(id: "p", status: .dismissed)]

    await viewModel.dismiss(pending)

    XCTAssertEqual(service.dismissed, ["p"])
    XCTAssertEqual(service.fetchedFamilies.count, 2)
    XCTAssertTrue(viewModel.visibleLeads.isEmpty)
    XCTAssertNil(viewModel.rowErrors["p"])
    XCTAssertTrue(viewModel.busyLeadIds.isEmpty)
  }

  func test_dismiss_failure_leavesLeadPendingWithInlineError() async {
    service.onFetch = { _ in InboxFixtures.inbox([self.pending]) }
    await viewModel.load(familyUnitId: "f1")
    service.dismissError = InboxTestError()

    await viewModel.dismiss(pending)

    XCTAssertEqual(viewModel.visibleLeads.map(\.status), [.pending], "a failed dismiss must not look dismissed")
    XCTAssertEqual(viewModel.rowErrors["p"], ProfileInboxViewModel.dismissFailedMessage)
    XCTAssertEqual(service.fetchedFamilies.count, 1, "no refetch after a failed dismiss")
    XCTAssertTrue(viewModel.busyLeadIds.isEmpty)
    XCTAssertEqual(viewModel.state, .loaded)
  }

  func test_dismiss_failureShowsServerMessageOnlyWhenOneIsProvided() async {
    service.onFetch = { _ in InboxFixtures.inbox([self.pending]) }
    await viewModel.load(familyUnitId: "f1")
    service.dismissError = ProfileInboxError(message: "Upgrade to keep managing leads.")

    await viewModel.dismiss(pending)

    XCTAssertEqual(viewModel.rowErrors["p"], "Upgrade to keep managing leads.")
  }

  func test_dismiss_retryAfterFailureClearsTheError() async {
    var leads = [pending]
    service.onFetch = { _ in InboxFixtures.inbox(leads) }
    await viewModel.load(familyUnitId: "f1")
    service.dismissError = InboxTestError()
    await viewModel.dismiss(pending)
    service.dismissError = nil
    leads = [InboxFixtures.lead(id: "p", status: .dismissed)]

    await viewModel.dismiss(pending)

    XCTAssertNil(viewModel.rowErrors["p"])
    XCTAssertTrue(viewModel.visibleLeads.isEmpty)
  }

  func test_dismiss_secondTapWhileTheFirstIsInFlight_sendsOnce() async {
    service.onFetch = { _ in InboxFixtures.inbox([self.pending]) }
    await viewModel.load(familyUnitId: "f1")
    let gate = AsyncGate()
    service.dismissGate = gate

    let first = Task { await viewModel.dismiss(pending) }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    await viewModel.dismiss(pending)
    gate.open()
    await first.value

    XCTAssertEqual(service.dismissed, ["p"], "a double tap must send one request")
  }

  func test_loadFailureMessage_matchesWeb() {
    XCTAssertEqual(ProfileInboxViewModel.loadFailedMessage, "Failed to load your inbox. Please try again.")
  }

  func test_dismiss_ignoresLeadsThatAreNotPending() async {
    service.onFetch = { _ in InboxFixtures.inbox([self.resolved]) }
    await viewModel.load(familyUnitId: "f1")

    await viewModel.dismiss(resolved)

    XCTAssertTrue(service.dismissed.isEmpty)
  }

  func test_switchingFamily_dropsTheOldListBeforeTheNewOneArrives() async {
    service.onFetch = { family in
      family == "f1" ? InboxFixtures.inbox([self.pending]) : InboxFixtures.inbox([self.resolved])
    }
    await viewModel.load(familyUnitId: "f1")

    let gate = AsyncGate()
    service.onFetch = { _ in
      await gate.wait()
      return InboxFixtures.inbox([self.resolved])
    }
    let reload = Task { await viewModel.load(familyUnitId: "f2") }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)

    XCTAssertTrue(viewModel.leads.isEmpty, "the other family's leads must not show while f2 loads")
    XCTAssertEqual(viewModel.state, .loading)
    await gate.open()
    await reload.value
    XCTAssertEqual(viewModel.leads.map(\.id), ["r"])
  }

  func test_slowAnswerForThePreviousFamily_isIgnored() async {
    let slow = AsyncGate()
    service.onFetch = { family in
      if family == "f1" {
        await slow.wait()
        return InboxFixtures.inbox([self.pending])
      }
      return InboxFixtures.inbox([self.resolved])
    }
    let first = Task { await viewModel.load(familyUnitId: "f1") }
    let entered = await slow.untilEntered()
    XCTAssertTrue(entered)
    await viewModel.load(familyUnitId: "f2")
    await slow.open()
    await first.value

    XCTAssertEqual(viewModel.leads.map(\.id), ["r"], "f1's late answer must not replace f2's inbox")
  }

  func test_leadAssigned_refetches() async {
    service.onFetch = { _ in InboxFixtures.inbox([self.pending]) }
    await viewModel.load(familyUnitId: "f1")
    service.onFetch = { _ in InboxFixtures.inbox([self.resolved]) }

    await viewModel.leadAssigned()

    XCTAssertEqual(viewModel.leads.map(\.status), [.resolved])
  }
}
