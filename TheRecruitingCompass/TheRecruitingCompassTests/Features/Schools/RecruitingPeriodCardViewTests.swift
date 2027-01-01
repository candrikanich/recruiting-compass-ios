import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// ios#1060: what the card actually puts on screen. The content model's tests can't tell whether a part is drawn.
final class RecruitingPeriodCardViewTests: SkeletonScreenTestCase {
  nonisolated deinit {}

  private var opened: [String] = []
  private let disclaimer = "Rules change. Confirm with the NCAA or the school."

  private func hostCard(
    day: String, division: String = "D1", sport: String = "Baseball", gender: String = "male",
    rules: [ContactWindowRule] = []
  ) -> UIWindow {
    let preferences = MockPreferenceService()
    var details = PlayerDetails.default
    details.primarySport = sport
    details.gender = gender
    details.graduationYear = 2029
    preferences.stubbedPlayerDetails = details
    let model = RecruitingPeriodCardViewModel(
      preferenceService: preferences, makeContactWindowService: { ContactWindowServiceImpl(fetch: { rules }) })
    let card = RecruitingPeriodCard(
      model: model, source: .athlete(userId: "a1"), division: division,
      now: DateFormatting.parseDateOnly(day)!, onRetry: {}, onUpdateDetails: {})
    let window = host(ScrollView { card }.environment(\.openURL, OpenURLAction { [weak self] url in
      self?.opened.append(url.absoluteString)
      return .handled
    }))
    window.frame = CGRect(x: 0, y: 0, width: 390, height: 3000)
    return window
  }

  private func shown(in window: UIWindow) async -> [String] {
    await reachable(in: window) { $0.contains(self.disclaimer) }
  }

  private func activate(_ label: String, in window: UIWindow) throws {
    let element = VoiceOverProbe.focusableElements(in: window).first { $0.accessibilityLabel == label }
    XCTAssertTrue(try XCTUnwrap(element, "no \(label)").accessibilityActivate(), label)
  }

  func test_aCheckedDate_showsTheSentence_itsRule_theSuggestion_andTheSources() async throws {
    let rule = ContactWindowRule(
      sport: "baseball", division: "D1", ruleKind: "date_before_grade", reference: "junior", windowDate: "Aug 1",
      notes: nil, gender: nil, sourceUrl: "https://example.test/rule", lastVerifiedOn: "2026-12-30")
    let window = hostCard(day: "2026-12-29", rules: [rule])
    defer { window.isHidden = true }

    let labels = await shown(in: window)

    XCTAssertEqual(labels, [
      "What coaches can do right now",
      "Quiet period. Through Jan 6, 2027. Next: Dead period, Jan 7 to Jan 10",
      "Coaches can",
      "For your grade and sport, coaches can't call or message you until Aug 1, 2027. You can write to them first.",
      "Check the NCAA's rules",
      "Last checked Dec 30, 2026",
      "Coaches can: Talk with you in person on their campus",
      "Coaches can't",
      "Coaches can't: Call, text, email or DM you, until Aug 1, 2027",
      "Coaches can't: Talk with you in person away from their campus",
      "Coaches can't: Watch you compete in person or visit your school",
      "What you can do now",
      "Email the coach so they know who you are. They can't write back until Aug 1, 2027.",
      disclaimer,
      "See what each period means",
      "NCAA dates",
      "Last verified Dec 29, 2026",
      "NCAA rules",
      "Last verified Dec 30, 2026"
    ])
    for label in ["Check the NCAA's rules", "NCAA dates", "NCAA rules"] { try activate(label, in: window) }
    XCTAssertEqual(opened, [
      "https://example.test/rule",
      RecruitingCalendar.calendar(sport: "Baseball", division: .d1, gender: "male")?.source ?? "",
      RecruitingRules.periodRulesSource.url
    ])
  }

  /// ios#1061: the card's link opens the explainer over the school page.
  func test_theFooterLink_opensTheExplainer() async throws {
    let window = hostCard(day: "2026-12-29")
    defer { window.isHidden = true }
    _ = await shown(in: window)

    try activate("See what each period means", in: window)

    for _ in 0..<60 where window.rootViewController?.presentedViewController == nil {
      try? await Task.sleep(for: .milliseconds(50))
    }
    XCTAssertNotNil(window.rootViewController?.presentedViewController)
  }

  func test_withoutACheckedDate_saysItDepends_andClaimsNoCheck() async {
    let window = hostCard(day: "2026-12-29")
    defer { window.isHidden = true }

    let labels = await shown(in: window)

    XCTAssertTrue(labels.contains(
      "Depends on your grade and sport. The NCAA also sets the first date coaches can contact you."), "\(labels)")
    XCTAssertTrue(labels.contains("Check the NCAA's rules"), "\(labels)")
    XCTAssertFalse(labels.contains { $0.hasPrefix("Last checked") }, "\(labels)")
  }

  func test_divisionTwo_showsTheAnyGradeSentence() async {
    let window = hostCard(day: "2026-12-29", division: "D2")
    defer { window.isHidden = true }

    let labels = await shown(in: window)

    XCTAssertTrue(labels.contains(RecruitingRules.d2FirstContactText), "\(labels)")
    XCTAssertTrue(labels.contains("Last checked Dec 30, 2026"), "\(labels)")
  }

  func test_womensBasketballInJuly_showsTheSportsNotes() async {
    let window = hostCard(day: "2027-07-10", sport: "Basketball", gender: "female")
    defer { window.isHidden = true }

    let labels = await shown(in: window)

    XCTAssertTrue(labels.contains(
      "In women's basketball, coaches can't call, message or talk with you or your family during July evaluation periods."),
      "\(labels)")
    XCTAssertTrue(labels.contains(
      "In your sport, coaches may only be allowed at certain events. Ask the event or the school."), "\(labels)")
  }
}
