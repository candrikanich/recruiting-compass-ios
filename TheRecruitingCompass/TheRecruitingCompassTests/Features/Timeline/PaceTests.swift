import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// The words and the action rule are shared with web: `statusScoreCalculation.spec.ts` pins the same values.
final class PaceTests: XCTestCase {
  nonisolated deinit {}

  private func breakdown(tasks: Double, conversations: Double, reach: Double) -> StatusScoreBreakdown {
    StatusScoreBreakdown(
      taskCompletionRate: tasks, interactionFrequencyScore: conversations, coachInterestScore: reach,
      academicStandingScore: 50)
  }

  func testLabels_matchWebWordForWord() {
    let expected: [(StatusLabel, String)] = [
      (.gettingStarted, "Getting started"),
      (.onTrack, "On pace"),
      (.slightlyBehind, "A few things to catch up on"),
      (.atRisk, "Let's get moving")
    ]
    for (label, text) in expected { XCTAssertEqual(label.displayText, text) }
  }

  func testUnknownLabel_showsNothing_neverTheRawValue() {
    XCTAssertNil(StatusLabel.unknown.displayText)
    XCTAssertNil(PaceRow.Pace(StatusScore(score: 50, label: .unknown)))
  }

  func testAction_isAboutTheWeakestPart_sameCasesAsWeb() {
    let cases: [(StatusScoreBreakdown, PaceAction)] = [
      (breakdown(tasks: 10, conversations: 60, reach: 20), .finishTask),
      (breakdown(tasks: 90, conversations: 40, reach: 60), .logConversation),
      (breakdown(tasks: 90, conversations: 80, reach: 20), .contactCoach),
      (breakdown(tasks: 50, conversations: 50, reach: 50), .logConversation),
      (breakdown(tasks: 40, conversations: 90, reach: 40), .contactCoach)
    ]
    for (parts, expected) in cases { XCTAssertEqual(PaceAction(for: parts), expected, "\(parts)") }
  }

  func testAction_wordsMatchWeb() {
    XCTAssertEqual(PaceAction.logConversation.text, "Log a coach conversation")
    XCTAssertEqual(PaceAction.contactCoach.text, "Contact a coach at another school")
    XCTAssertEqual(PaceAction.finishTask.text, "Finish a task for this year")
  }

  func testEveryKnownLabel_comesWithAnAction() {
    for label in [StatusLabel.gettingStarted, .onTrack, .slightlyBehind, .atRisk] {
      let pace = PaceRow.Pace(StatusScore(score: 50, label: label, breakdown: nil))
      XCTAssertEqual(pace?.label, label.displayText)
      XCTAssertEqual(pace?.action, .logConversation)
    }
  }

  func testAction_opensTheMatchingPlaceFromHome() {
    XCTAssertEqual(PaceAction.logConversation.nextUpDestination, .logInteraction)
    XCTAssertEqual(PaceAction.contactCoach.nextUpDestination, .coaches)
    XCTAssertEqual(PaceAction.finishTask.nextUpDestination, .timeline)
  }
}
