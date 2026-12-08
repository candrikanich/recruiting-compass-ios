import XCTest
@testable import TheRecruitingCompass

final class TrialPlanParityTests: XCTestCase {
  private let now = Date(timeIntervalSince1970: 1_788_264_000) // 2026-09-01T12:00:00Z, Tuesday 8am Eastern

  private func sub(_ status: SubscriptionStatus, trialEndsAt: Date?) -> FamilySubscription {
    FamilySubscription(
      familyUnitId: "fam-1", status: status, source: "test", trialEndsAt: trialEndsAt, currentPeriodEnd: nil
    )
  }

  private func trial(endingIn seconds: TimeInterval) -> FamilySubscription {
    sub(.trialing, trialEndsAt: now.addingTimeInterval(seconds))
  }

  func test_seePlanLink_matchesWebWording() {
    XCTAssertEqual(TrialCopy.seePlanLink, "See your plan")
  }

  func test_trialEndsMessage_namesEasternDate() {
    XCTAssertEqual(
      trial(endingIn: 5 * 86_400).trialEndsMessage(now: now, countdownVisible: true),
      "Your free trial ends Sunday, September 6."
    )
  }

  func test_trialEndsMessage_usesEasternCalendarNotUTC() {
    // 02:00 UTC on Sep 7 is still Sunday evening in New York.
    let endsAt = Date(timeIntervalSince1970: 1_788_746_400)
    XCTAssertEqual(
      sub(.trialing, trialEndsAt: endsAt).trialEndsMessage(now: now, countdownVisible: true),
      "Your free trial ends Sunday, September 6."
    )
  }

  func test_trialEndsMessage_todayAndTomorrow() {
    XCTAssertEqual(
      trial(endingIn: 3_600).trialEndsMessage(now: now, countdownVisible: true),
      "Your free trial ends today."
    )
    XCTAssertEqual(
      trial(endingIn: 86_400).trialEndsMessage(now: now, countdownVisible: true),
      "Your free trial ends tomorrow, Wednesday, September 2."
    )
  }

  func test_trialEndsMessage_hiddenWhileHeldEndedOrDateMissing() {
    XCTAssertNil(trial(endingIn: 3 * 86_400).trialEndsMessage(now: now, countdownVisible: false))
    XCTAssertNil(trial(endingIn: -3_600).trialEndsMessage(now: now, countdownVisible: true))
    XCTAssertNil(sub(.trialing, trialEndsAt: nil).trialEndsMessage(now: now, countdownVisible: true))
  }

  func test_trialEndsMessage_neverForNonTrialingFamilies() {
    for status in [SubscriptionStatus.founding, .active, .readOnly, .comp, .unknown] {
      let other = sub(status, trialEndsAt: now.addingTimeInterval(3 * 86_400))
      XCTAssertNil(other.trialEndsMessage(now: now, countdownVisible: true), "\(status)")
    }
  }

  func test_trialCopyNeverShowsAPrice() {
    let messages = [
      trial(endingIn: 5 * 86_400).trialEndsMessage(now: now, countdownVisible: true),
      TrialCopy.seePlanLink
    ]
    for message in messages {
      XCTAssertFalse(try XCTUnwrap(message).contains("$"))
    }
  }
}
