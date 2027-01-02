import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// ios#1120 on the real message sheet: a text the athlete asked for says when it can't be one, and passes the same
/// checks before it leaves.
final class CoachMessageChannelScreenTests: SkeletonScreenTestCase {
  nonisolated deinit {}

  private let sendText = "Send text to coach"
  private let cases = MessageGoalsViewModelTests()

  override func setUp() {
    super.setUp()
    cases.setUp()
  }

  override func tearDown() {
    cases.tearDown()
    super.tearDown()
  }

  func test_aGoalWithNoText_saysSoOnScreen() async throws {
    let (window, _) = await openSheet()
    defer { window.isHidden = true }
    try await tap("Introduce myself", in: window)
    let labels = await reachable(in: window) { $0.contains { $0.contains("can't be sent as a text") } }
    XCTAssertTrue(
      labels.contains("This message can't be sent as a text, so it's written as an email."), "\(labels)")
  }

  func test_aGoalWithAText_saysNothing() async throws {
    let (window, _) = await openSheet()
    defer { window.isHidden = true }
    try await tap("Share an update", in: window)
    let labels = await reachable(in: window) { $0.contains("Continue") }
    XCTAssertFalse(labels.contains { $0.contains("can't be sent as a text") }, "\(labels)")
  }

  // MARK: - Checks before a text leaves

  func test_sendingAText_isHeldByTheGuardianLock() async throws {
    let guardian = MockGuardianService()
    guardian.mockStatus = GuardianStatus(
      locked: true, guardianEmailMasked: "p***@example.com", expiresAt: nil, status: "pending")
    let (window, goals) = await openSheet(guardian: guardian)
    defer { window.isHidden = true }

    try await previewUpdate(goals, in: window)
    try await tap(sendText, in: window)

    await assertShows("Your guardian hasn't confirmed your account yet", in: window)
    XCTAssertFalse(handedOff, "a locked athlete reached Messages")
  }

  func test_sendingAText_isHeldByTheMessageFrequencyCheck() async throws {
    let (window, goals) = await openSheet(messages: RecentlyMessaged())
    defer { window.isHidden = true }

    try await previewUpdate(goals, in: window)
    try await tap(sendText, in: window)

    await assertShows("You last messaged this program", in: window)
    XCTAssertFalse(handedOff, "a repeat message reached Messages without a second tap")
  }

  func test_aTextWithAnUnfilledBlank_cannotBeSent() async throws {
    let (window, goals) = await openSheet()
    defer { window.isHidden = true }

    try await previewUpdate(goals, in: window)
    goals.composer.editedBody = "Hi [Coach name]"
    try? await Task.sleep(for: .milliseconds(300))

    let send = try XCTUnwrap(
      VoiceOverProbe.focusableElements(in: window).first { $0.accessibilityLabel == sendText })
    XCTAssertTrue(send.accessibilityTraits.contains(.notEnabled), "Send text should be off")
  }

  // MARK: - Helpers

  private var handedOff: Bool { cases.harness.transport.events.contains { $0.name == "message_opened" } }

  private func openSheet(
    messages: any AthleteMessagesServicing = CapturingMessages(),
    guardian: MockGuardianService = MockGuardianService()
  ) async -> (UIWindow, MessageGoalsViewModel) {
    let goals = await cases.makeGoals(messages: messages, guardian: guardian)
    goals.composer.configureContext(
      loggedBy: "u1", familyUnitId: "f1", athleteUserId: "a1", accessToken: { "token" })
    let context = QuickCommunicationContext(
      coach: goals.composer.coach, schoolName: "Duke University", channel: .text)
    let window = host(
      QuickCommunicationView(context: context, goals: goals)
        .environment(NuxProgressManager.shared)
        .environment(\.periodNoteService, PeriodNoteService(
          athleteDetails: { _ in .default }, schoolDivision: { _ in nil }, now: { .now },
          athleteSource: .athlete(userId: "a1"))))
    return (window, goals)
  }

  private func previewUpdate(_ goals: MessageGoalsViewModel, in window: UIWindow) async throws {
    try await tap("Share an update", in: window)
    goals.composer.authoredValues["updateHook"] = "I hit .400 this fall."
    try await tap("Continue", in: window)
    _ = await reachable(in: window) { $0.contains(self.sendText) }
    XCTAssertEqual(goals.composer.channel, .text)
  }

  private func assertShows(
    _ text: String, in window: UIWindow, file: StaticString = #filePath, line: UInt = #line
  ) async {
    let labels = await reachable(in: window) { $0.contains { $0.contains(text) } }
    XCTAssertTrue(labels.contains { $0.contains(text) }, "\(labels)", file: file, line: line)
  }

  private func tap(_ label: String, in window: UIWindow) async throws {
    _ = await reachable(in: window) { $0.contains { $0.hasPrefix(label) } }
    let element = VoiceOverProbe.focusableElements(in: window).first { $0.accessibilityLabel?.hasPrefix(label) == true }
    XCTAssertTrue(try XCTUnwrap(element, "no \(label)").accessibilityActivate(), label)
    try? await Task.sleep(for: .milliseconds(700))
  }
}

private struct RecentlyMessaged: AthleteMessagesServicing {
  func checkSend(_ input: SendCheckInput, accessToken: String?) async throws -> SendCheckResult {
    SendCheckResult(programNoteReused: false, daysSinceLastContact: 1, recentContact: true, messageCountToSchool: 1)
  }

  func logSend(_ input: LogMessageInput, accessToken: String?) async throws {}
}
