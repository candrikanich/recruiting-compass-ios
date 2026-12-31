import XCTest
@testable import TheRecruitingCompass

/// The closing suggestion in the composer. Cases match web `MessageComposer.spec.ts`.
@MainActor
final class QuickCommunicationClosingNudgeTests: XCTestCase {
  nonisolated deinit {}

  private let passive = "New film is up. Let me know if you’re interested."

  private func makeViewModel(
    _ body: String, channel: QuickCommunicationViewModel.SendChannel = .email, isFirstContact: Bool = false
  ) -> QuickCommunicationViewModel {
    let viewModel = QuickCommunicationViewModel(
      coach: Coach(id: "c1", firstName: "Sam", lastName: "Smith", email: "s@example.com", phone: "5555550123",
                   position: "Head coach", schoolId: "s1", createdAt: "", updatedAt: ""),
      schoolName: "Lakeshore University")
    viewModel.selectTemplate(nil, channel: channel, closingStarters: isFirstContact ? ["Any advice?"] : [])
    viewModel.editedBody = body
    return viewModel
  }

  func test_use_replacesOnlyThePassiveLine_thenGoesAway() throws {
    let viewModel = makeViewModel(passive)
    let option = try XCTUnwrap(viewModel.closingNudge?.options.first)
    XCTAssertEqual(viewModel.editableBody, passive, "nothing changes until they pick one")
    viewModel.useClosingQuestion(option)
    XCTAssertEqual(
      viewModel.editableBody, "New film is up. What would be the best next step for me with your program?")
    XCTAssertNil(viewModel.closingNudge)
  }

  func test_neverHoldsTheSend() {
    let viewModel = makeViewModel(passive)
    XCTAssertNotNil(viewModel.closingNudge)
    XCTAssertFalse(viewModel.isSendBlocked)
  }

  func test_dismiss_lastsUntilAnotherMessageStarts() {
    let viewModel = makeViewModel(passive)
    viewModel.isClosingNudgeDismissed = true
    XCTAssertNil(viewModel.closingNudge)
    viewModel.selectTemplate(nil, channel: .email)
    viewModel.editedBody = passive
    XCTAssertNotNil(viewModel.closingNudge)
  }

  func test_hidden_whenTheMessageEndsWithAQuestion_orIsADirectMessage() {
    XCTAssertNil(makeViewModel("New film is up. Would a call work this week?").closingNudge)
    XCTAssertNil(makeViewModel(passive, channel: .dm).closingNudge)
  }

  func test_text_offersOnlyQuestionsThatFit() {
    XCTAssertEqual(makeViewModel(passive, channel: .text).closingNudge?.options.count, 2)
    let long = String(repeating: "a", count: 460) + ". Let me know if you're interested."
    XCTAssertNil(makeViewModel(long, channel: .text).closingNudge)
  }

  func test_firstText_showsTheSuggestionInPlaceOfTheWarning_untilDismissed() {
    let viewModel = makeViewModel(passive, channel: .text, isFirstContact: true)
    XCTAssertFalse(viewModel.preSendIssues.contains { $0.kind == "noClosingQuestion" })
    viewModel.isClosingNudgeDismissed = true
    XCTAssertTrue(viewModel.preSendIssues.contains { $0.kind == "noClosingQuestion" })
  }
}
