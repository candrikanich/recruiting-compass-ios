import XCTest
@testable import TheRecruitingCompass

final class FamilySubscriptionTests: XCTestCase {
  private let now = Date(timeIntervalSince1970: 1_788_264_000) // 2026-09-03T12:00:00Z

  private func sub(
    _ status: SubscriptionStatus,
    trialEndsAt: Date? = nil,
    currentPeriodEnd: Date? = nil
  ) -> FamilySubscription {
    FamilySubscription(
      familyUnitId: "fam-1", status: status, source: "founding",
      trialEndsAt: trialEndsAt, currentPeriodEnd: currentPeriodEnd
    )
  }

  func test_canWrite_matrix() {
    for answer in [true, false, nil] as [Bool?] {
      for kind in [SubscriptionStatus.founding, .active, .comp] {
        XCTAssertEqual(sub(kind).canWrite(trialRunning: answer), true, "\(kind)")
      }
      for kind in [SubscriptionStatus.readOnly, .unknown] {
        XCTAssertEqual(sub(kind).canWrite(trialRunning: answer), false, "\(kind)")
      }
      // The server's word wins whatever the end date says (#931).
      for endsAt in [Date.distantPast, .distantFuture] {
        XCTAssertEqual(sub(.trialing, trialEndsAt: endsAt).canWrite(trialRunning: answer), answer)
      }
    }
  }

  func test_planLabel_followsTheServerOverTheDeviceClock() {
    let past = sub(.trialing, trialEndsAt: now.addingTimeInterval(-86_400))
    let future = sub(.trialing, trialEndsAt: now.addingTimeInterval(3 * 86_400))
    XCTAssertEqual(past.planLabel(role: .parent, now: now, trialRunning: true), "Free trial")
    XCTAssertEqual(future.planLabel(role: .parent, now: now, trialRunning: false), "Free trial ended")
    XCTAssertEqual(future.planLabel(role: .parent, now: now, trialRunning: true), "Free trial — 3 days left")
  }

  func test_trialDaysLeft() {
    XCTAssertNil(sub(.founding).trialDaysLeft(now: now))
    XCTAssertEqual(sub(.trialing, trialEndsAt: now.addingTimeInterval(7 * 86_400)).trialDaysLeft(now: now), 7)
    XCTAssertNil(sub(.trialing, trialEndsAt: now.addingTimeInterval(-86_400)).trialDaysLeft(now: now))
  }

  func test_planLabel_trialCountdownHidden() {
    let trial = sub(.trialing, trialEndsAt: now.addingTimeInterval(7 * 86_400))
    XCTAssertEqual(trial.planLabel(role: .parent, now: now, countdownVisible: false), "Free trial")
    XCTAssertEqual(trial.planLabel(role: .parent, now: now, countdownVisible: true), "Free trial — 7 days left")
    XCTAssertEqual(sub(.founding).planLabel(role: .parent, now: now, countdownVisible: false), "Founding Family — free for life")
  }

  func test_planLabel() {
    XCTAssertEqual(sub(.founding).planLabel(role: .parent, now: now), "Founding Family — free for life")
    XCTAssertEqual(sub(.comp).planLabel(role: .parent, now: now), "Complimentary access")
    XCTAssertEqual(sub(.readOnly).planLabel(role: .parent, now: now), "Read-only — subscription needed")
    XCTAssertEqual(
      sub(.trialing, trialEndsAt: now.addingTimeInterval(7 * 86_400)).planLabel(role: .parent, now: now),
      "Free trial — 7 days left"
    )
    let renews = Date(timeIntervalSince1970: 1_819_800_000) // 2027-09-03
    XCTAssertTrue(sub(.active, currentPeriodEnd: renews).planLabel(role: .parent, now: now).hasPrefix("Active — renews "))
    XCTAssertEqual(PlanLabel.unavailable, "Plan unavailable")
  }

  func test_decodesSnakeCaseAndUnknownStatus() throws {
    let json = """
    {"family_unit_id":"fam-1","status":"paused","source":"apple",
     "trial_ends_at":null,"current_period_end":"2027-09-03T00:00:00+00:00",
     "provider_customer_id":null,"provider_product_id":null,
     "created_at":"2026-09-03T00:00:00+00:00","updated_at":"2026-09-03T00:00:00+00:00"}
    """.data(using: .utf8)!
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let decoded = try decoder.decode(FamilySubscription.self, from: json)
    XCTAssertEqual(decoded.status, .unknown)
    XCTAssertEqual(decoded.source, "apple")
    XCTAssertNotNil(decoded.currentPeriodEnd)
  }

  // MARK: trial countdown (ios#542), mirrors web domain/billing/trialLifecycle.ts

  private func trial(endingIn seconds: TimeInterval) -> FamilySubscription {
    sub(.trialing, trialEndsAt: now.addingTimeInterval(seconds))
  }

  func test_trialDaysLeft_nilWithoutEndDate() {
    XCTAssertNil(sub(.trialing, trialEndsAt: nil).trialDaysLeft(now: now))
  }

  func test_trialDaysLeft_usesEasternCalendarDays() {
    // now = Sep 3 08:00 Eastern. Ending Sep 4 00:30 Eastern is "tomorrow" even though only 16.5h away.
    XCTAssertEqual(trial(endingIn: 16.5 * 3_600).trialDaysLeft(now: now), 1)
    // Ending later today is day 0 ("ends today").
    XCTAssertEqual(trial(endingIn: 3_600).trialDaysLeft(now: now), 0)
  }

  func test_trialBannerDays_thresholdIsSevenDays() {
    XCTAssertEqual(trial(endingIn: 7 * 86_400).trialBannerDays(now: now, countdownVisible: true), 7)
    XCTAssertNil(trial(endingIn: 8 * 86_400).trialBannerDays(now: now, countdownVisible: true))
    XCTAssertEqual(trial(endingIn: 3_600).trialBannerDays(now: now, countdownVisible: true), 0)
  }

  func test_trialBannerDays_hiddenForEndedHeldOrNonTrialing() {
    XCTAssertNil(trial(endingIn: -3_600).trialBannerDays(now: now, countdownVisible: true))
    XCTAssertNil(trial(endingIn: 3 * 86_400).trialBannerDays(now: now, countdownVisible: false))
    XCTAssertNil(sub(.trialing, trialEndsAt: nil).trialBannerDays(now: now, countdownVisible: true))
    for status in [SubscriptionStatus.founding, .comp, .active, .readOnly, .unknown] {
      let other = sub(status, trialEndsAt: now.addingTimeInterval(3 * 86_400))
      XCTAssertNil(other.trialBannerDays(now: now, countdownVisible: true), "\(status)")
    }
  }

  func test_trialBannerMessage_matchesWebWording() {
    XCTAssertEqual(TrialCopy.bannerMessage(daysLeft: 0), "Your free trial ends today.")
    XCTAssertEqual(TrialCopy.bannerMessage(daysLeft: 1), "Your free trial ends tomorrow.")
    XCTAssertEqual(TrialCopy.bannerMessage(daysLeft: 5), "Your free trial ends in 5 days.")
  }

  func test_planLabel_trialWording() {
    XCTAssertEqual(trial(endingIn: 3_600).planLabel(role: .parent, now: now), "Free trial — ends today")
    XCTAssertEqual(trial(endingIn: 86_400).planLabel(role: .parent, now: now), "Free trial — 1 day left")
    XCTAssertEqual(trial(endingIn: -3_600).planLabel(role: .parent, now: now), "Free trial ended")
    XCTAssertEqual(sub(.trialing, trialEndsAt: nil).planLabel(role: .parent, now: now), "Free trial ended")
  }
}
