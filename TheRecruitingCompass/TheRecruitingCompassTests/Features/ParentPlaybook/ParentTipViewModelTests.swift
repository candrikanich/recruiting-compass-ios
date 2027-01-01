import XCTest
@testable import TheRecruitingCompass

@MainActor
final class ParentTipViewModelTests: XCTestCase {
  private var service = FakeParentPlaybookService()
  private var analytics: AnalyticsHarness?
  private var failures: [Error] = []

  override func setUp() async throws {
    service = FakeParentPlaybookService()
    analytics = AnalyticsHarness()
    failures = []
  }

  override func tearDown() async throws {
    analytics?.restore()
  }

  private var events: [String] { analytics?.transport.events.map(\.name) ?? [] }

  private func makeViewModel(now: Date = .now, calendar: Calendar = .current) -> ParentTipViewModel {
    ParentTipViewModel(
      service: service, now: { now }, calendar: calendar,
      reportFailure: { [weak self] in self?.failures.append($0) })
  }

  private func tip(_ id: String) -> ParentTip { FakeParentPlaybookService.tip(id) }

  /// A parent on athlete `a` with tip `t1` up.
  private func loaded() async -> ParentTipViewModel {
    service.answerTip = { _ in FakeParentPlaybookService.tip("t1") }
    let viewModel = makeViewModel()
    await viewModel.show(athleteId: "a")
    return viewModel
  }

  // MARK: - Asking

  func test_noAthleteSelected_asksForNothing() async {
    let viewModel = makeViewModel()
    await viewModel.show(athleteId: nil)
    await viewModel.reload()

    XCTAssertTrue(service.tipRequests.isEmpty)
    XCTAssertNil(viewModel.tip)
  }

  func test_request_sendsTheAthleteAndTheParentsLocalGregorianDay() async {
    // 12:30 UTC on Dec 31 is already Jan 1 in Kiritimati (UTC+14).
    let now = Date(timeIntervalSince1970: 1_798_720_200)
    var calendar = Calendar(identifier: .buddhist)
    calendar.timeZone = TimeZone(identifier: "Pacific/Kiritimati") ?? .gmt
    await makeViewModel(now: now, calendar: calendar).show(athleteId: "a")

    XCTAssertEqual(service.tipRequests, [.init(athleteId: "a", today: "2027-01-01")])
  }

  func test_noTip_showsNothingAndSendsNoEvent() async {
    let viewModel = makeViewModel()
    await viewModel.show(athleteId: "a")

    XCTAssertNil(viewModel.tip)
    XCTAssertEqual(events, [])
  }

  func test_loadFailure_leavesTheCardOut_andDropsAnOlderTip() async {
    let viewModel = await loaded()
    service.answerTip = { _ in throw ParentPlaybookError.server(500) }
    await viewModel.reload()

    XCTAssertNil(viewModel.tip)
    XCTAssertEqual(failures.count, 1)
  }

  func test_aCancelledRequest_keepsTheTip_andReportsNothing() async {
    let viewModel = await loaded()
    service.answerTip = { _ in throw URLError(.cancelled) }
    await viewModel.reload()

    XCTAssertEqual(viewModel.tip, tip("t1"))
    XCTAssertTrue(failures.isEmpty)
  }

  // MARK: - Switching athletes

  func test_switchingAthletes_dropsTheOldTipAtOnce_andAsksForTheNewOne() async {
    let viewModel = await loaded()
    let gate = AsyncGate()
    service.answerTip = { _ in
      await gate.wait()
      return FakeParentPlaybookService.tip("t2")
    }
    let switching = Task { await viewModel.show(athleteId: "b") }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)

    XCTAssertNil(viewModel.tip, "the first athlete's tip must not stay up while the next one loads")
    gate.open()
    await switching.value
    XCTAssertEqual(viewModel.tip, tip("t2"))
    XCTAssertEqual(service.tipRequests.map(\.athleteId), ["a", "b"])
  }

  func test_aLateAnswerForThePreviousAthlete_isIgnored() async {
    let gate = AsyncGate()
    service.answerTip = { athlete in
      guard athlete == "a" else { return FakeParentPlaybookService.tip("for-b") }
      await gate.wait()
      return FakeParentPlaybookService.tip("for-a")
    }
    let viewModel = makeViewModel()
    let first = Task { await viewModel.show(athleteId: "a") }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    await viewModel.show(athleteId: "b")
    gate.open()
    await first.value

    XCTAssertEqual(viewModel.tip, tip("for-b"))
  }

  func test_aLateAnswer_isIgnoredOnceNoAthleteIsSelected() async {
    let gate = AsyncGate()
    service.answerTip = { _ in
      await gate.wait()
      return FakeParentPlaybookService.tip("for-a")
    }
    let viewModel = makeViewModel()
    let first = Task { await viewModel.show(athleteId: "a") }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    await viewModel.show(athleteId: nil)
    gate.open()
    await first.value

    XCTAssertNil(viewModel.tip)
    XCTAssertEqual(events, [])
  }

  func test_aLateFailureForThePreviousAthlete_keepsTheNewTip() async {
    let gate = AsyncGate()
    service.answerTip = { athlete in
      guard athlete == "a" else { return FakeParentPlaybookService.tip("for-b") }
      await gate.wait()
      throw ParentPlaybookError.server(500)
    }
    let viewModel = makeViewModel()
    let first = Task { await viewModel.show(athleteId: "a") }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    await viewModel.show(athleteId: "b")
    gate.open()
    await first.value

    XCTAssertEqual(viewModel.tip, tip("for-b"))
  }

  // MARK: - Dismissing

  func test_dismiss_hidesTheTip_andSendsItsId() async {
    let viewModel = await loaded()
    await viewModel.dismiss()

    XCTAssertNil(viewModel.tip)
    XCTAssertFalse(viewModel.dismissFailed)
    XCTAssertEqual(service.dismissed, ["t1"])
  }

  func test_failedDismiss_putsTheTipBack_saysSo_andCanBeTriedAgain() async {
    let viewModel = await loaded()
    service.answerDismiss = { throw ParentPlaybookError.server(500) }
    await viewModel.dismiss()

    XCTAssertEqual(viewModel.tip, tip("t1"))
    XCTAssertTrue(viewModel.dismissFailed)
    XCTAssertEqual(failures.count, 1)

    service.answerDismiss = {}
    await viewModel.dismiss()
    XCTAssertNil(viewModel.tip)
    XCTAssertFalse(viewModel.dismissFailed)
    XCTAssertEqual(service.dismissed, ["t1", "t1"])
  }

  func test_aReloadDuringADismissal_doesNotBringTheTipBack() async {
    let viewModel = await loaded()
    let gate = AsyncGate()
    service.answerDismiss = { await gate.wait() }
    let dismissing = Task { await viewModel.dismiss() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    await viewModel.reload()

    XCTAssertNil(viewModel.tip)
    gate.open()
    await dismissing.value
    XCTAssertNil(viewModel.tip)
  }

  func test_aDismissalThatFailsAfterAReload_stillPutsTheTipBack() async {
    let viewModel = await loaded()
    let gate = AsyncGate()
    service.answerDismiss = {
      await gate.wait()
      throw ParentPlaybookError.server(500)
    }
    let dismissing = Task { await viewModel.dismiss() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    await viewModel.reload()
    gate.open()
    await dismissing.value

    XCTAssertEqual(viewModel.tip, tip("t1"))
    XCTAssertTrue(viewModel.dismissFailed)
  }

  func test_aDismissalThatFailsAfterSwitching_doesNotPutTheTipOnTheNewAthlete() async {
    let viewModel = await loaded()
    let gate = AsyncGate()
    service.answerDismiss = {
      await gate.wait()
      throw ParentPlaybookError.server(500)
    }
    let dismissing = Task { await viewModel.dismiss() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    service.answerTip = { _ in nil }
    await viewModel.show(athleteId: "b")
    gate.open()
    await dismissing.value

    XCTAssertNil(viewModel.tip)
    XCTAssertFalse(viewModel.dismissFailed)
  }

  func test_switchingAthletes_clearsADismissFailure() async {
    let viewModel = await loaded()
    service.answerDismiss = { throw ParentPlaybookError.server(500) }
    await viewModel.dismiss()
    await viewModel.show(athleteId: "b")

    XCTAssertFalse(viewModel.dismissFailed)
  }

  // MARK: - Analytics

  func test_events_carryNothingAboutTheTip() async {
    let viewModel = await loaded()
    viewModel.linkOpened()
    await viewModel.dismiss()

    XCTAssertEqual(events, ["parent_tip_shown", "parent_tip_link_opened", "parent_tip_dismissed"])
    for event in analytics?.transport.events ?? [] {
      // `platform` is what `Analytics.capture` adds to every event.
      XCTAssertEqual(Set(event.properties.keys), ["platform"], event.name)
    }
  }

  func test_aTipThatStaysOrComesBack_isCountedOnce() async {
    let viewModel = await loaded()
    await viewModel.reload()
    service.answerDismiss = { throw ParentPlaybookError.server(500) }
    await viewModel.dismiss()

    XCTAssertEqual(events, ["parent_tip_shown", "parent_tip_dismissed"])
  }
}
