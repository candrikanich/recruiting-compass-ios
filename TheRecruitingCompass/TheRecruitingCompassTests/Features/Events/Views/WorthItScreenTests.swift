import Supabase
import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// The questions on the real event screen and in their sheet, read the way VoiceOver would.
final class WorthItScreenTests: SkeletonScreenTestCase {
  nonisolated deinit {}

  private let answers = MockWorthItService()
  private let openLabel = "Go through the questions"

  private func event(type: String) -> FullEvent {
    .demo(name: "Demo Event", startDate: "2099-06-12", type: type, familyUnitId: "f1")
  }

  private func page(type: String) -> some View {
    let events = MockEventsService()
    events.stubbedFetchedEvent = event(type: type)
    return NavigationStack {
      EventDetailView(
        eventId: "e1", eventsService: events, stepsService: MockEventStepsService(), worthItService: answers,
        familyManager: family, authManager: mockAuth)
    }
  }

  func test_tournament_offersTheQuestions_andAGameDoesNot() async {
    for (type, isOffered) in [("tournament", true), ("game", false)] {
      let window = host(page(type: type))
      defer { window.isHidden = true }
      let labels = await reachable(in: window) { $0.contains(self.openLabel) || ($0.contains("Add metric") && !isOffered) }
      XCTAssertEqual(labels.contains(openLabel), isOffered, "\(type): \(labels)")
      XCTAssertTrue(labels.contains { $0.contains("Demo Event") }, "\(labels)")
    }
  }

  func test_sheet_showsSavedAnswers_andNoVerdict_atTheLargestTextSize() async {
    answers.column = ["coaches": "Two are confirmed"]
    let sheet = WorthItSheet(event: event(type: "camp"), service: answers, onSaved: {})
    let window = host(sheet.environment(\.dynamicTypeSize, .accessibility5))
    defer { window.isHidden = true }
    let labels = await reachable(in: window) { $0.contains("1 of 5 answered") }
    XCTAssertTrue(labels.contains("1 of 5 answered"), "\(labels)")
    XCTAssertTrue(
      labels.contains("Talk these through before you pay. There's no score, and you can skip any question."), "\(labels)")
    XCTAssertTrue(labels.contains { $0.contains(WorthItQuestion.coaches.question) }, "\(labels)")
  }

  private func alertAfterSaving(_ viewModel: WorthItViewModel) async -> UIAlertController? {
    let window = host(WorthItSheet(viewModel: viewModel, onSaved: {}))
    defer { window.isHidden = true }
    _ = await reachable(in: window) { $0.contains("of 5 answered") }
    let isSaved = await viewModel.save()
    XCTAssertFalse(isSaved)
    for _ in 0..<50 {
      if let alert = window.rootViewController?.presentedViewController as? UIAlertController { return alert }
      try? await Task.sleep(for: .milliseconds(50))
    }
    return nil
  }

  private func loaded() async -> WorthItViewModel {
    let viewModel = WorthItViewModel(event: event(type: "camp"), service: answers)
    await viewModel.load()
    return viewModel
  }

  func test_relativesChangedAnswers_areNamedInAnAlert_beforeASecondSave() async {
    let viewModel = await loaded()
    viewModel.type("$500", for: .cost)
    viewModel.type("No", for: .level)
    answers.relativeSaves(["cost": "$200", "level": "Yes"])
    let alert = await alertAfterSaving(viewModel)
    XCTAssertEqual(alert?.title, "Your answers aren't saved yet")
    XCTAssertTrue(alert?.message?.contains(WorthItQuestion.cost.question) == true, alert?.message ?? "no alert")
    XCTAssertTrue(alert?.message?.contains(WorthItQuestion.level.question) == true, alert?.message ?? "no alert")
    XCTAssertEqual(answers.column, ["cost": "$200", "level": "Yes"])
  }

  func test_failedSave_showsAnAlert() async {
    let viewModel = await loaded()
    viewModel.type("$500", for: .cost)
    answers.saveError = URLError(.notConnectedToInternet)
    let alert = await alertAfterSaving(viewModel)
    XCTAssertEqual(alert?.title, "Couldn't save your answers")
    XCTAssertEqual(viewModel.typed[.cost], "$500")
  }

  func test_sheet_failedLoad_offersARetry() async {
    answers.fetchError = URLError(.notConnectedToInternet)
    let window = host(WorthItSheet(event: event(type: "camp"), service: answers, onSaved: {}))
    defer { window.isHidden = true }
    let message = "Couldn't load your answers. Check your connection and try again."
    let labels = await reachable(in: window) { $0.contains(message) }
    XCTAssertTrue(labels.contains(message), "\(labels)")
    XCTAssertTrue(labels.contains("Try again"), "\(labels)")
  }

  func test_sophomoreHelp_campsAreAboutFit_notExposure() async {
    let window = host(NavigationStack { HelpSectionDetailView(section: .phases) })
    defer { window.isHidden = true }
    let advice = "look into camps and showcases that fit your level and target schools"
    let labels = await reachable(in: window) { $0.contains(advice) }
    XCTAssertTrue(labels.contains { $0.contains(advice) }, "\(labels)")
    XCTAssertFalse(labels.contains { $0.contains("exposure") }, "\(labels)")
  }
}
