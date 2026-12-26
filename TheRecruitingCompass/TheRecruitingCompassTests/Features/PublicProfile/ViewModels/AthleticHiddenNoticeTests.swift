import SwiftUI
import UIKit
import XCTest
@testable import TheRecruitingCompass

/// Parity with web#2172: a note on the public profile editor when the minors backfill hid athletic details.
@MainActor
final class AthleticHiddenNoticeTests: XCTestCase {
    nonisolated deinit {}

    private func decode(_ extra: String) throws -> PlayerProfile {
        let json = """
        {"id": "p1", "user_id": "u1", "family_unit_id": "f1", "hash_slug": "ab12cd",
         "is_published": true, "created_at": "", "updated_at": ""\(extra)}
        """
        return try JSONDecoder().decode(PlayerProfile.self, from: Data(json.utf8))
    }

    private func profile(
        showAthletic: Bool = false, noticeAt: String? = "2026-12-11T10:00:00Z", dismissedAt: String? = nil
    ) -> PlayerProfile {
        var profile = PlayerProfile(
            id: "p1", userId: "u1", familyUnitId: "f1", hashSlug: "ab12cd", isPublished: true,
            headerColor: "slate", showAthletic: showAthletic, createdAt: "", updatedAt: ""
        )
        profile.athleticHiddenNoticeAt = noticeAt
        profile.athleticHiddenNoticeDismissedAt = dismissedAt
        return profile
    }

    private func loadedVM(_ profile: PlayerProfile) async -> (PublicProfileViewModel, MockPublicProfileManaging) {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = profile
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        await vm.load()
        return (vm, mock)
    }

    // MARK: decode

    func testDecodesNoticeTimestampsWhenPresent() throws {
        let decoded = try decode(
            #", "athletic_hidden_notice_at": "2026-12-11T10:00:00Z", "athletic_hidden_notice_dismissed_at": "2026-12-12T09:00:00Z""#
        )
        XCTAssertEqual(decoded.athleticHiddenNoticeAt, "2026-12-11T10:00:00Z")
        XCTAssertEqual(decoded.athleticHiddenNoticeDismissedAt, "2026-12-12T09:00:00Z")
    }

    func testOldServerWithoutNoticeColumnsDecodesToNil() throws {
        let decoded = try decode("")
        XCTAssertNil(decoded.athleticHiddenNoticeAt)
        XCTAssertNil(decoded.athleticHiddenNoticeDismissedAt)
    }

    // MARK: visibility

    func testShowsNoteWhenNoticeSetNotDismissedAndAthleticHidden() async {
        let (vm, _) = await loadedVM(profile())
        XCTAssertTrue(vm.showAthleticNotice)
    }

    func testHidesNoteWhenAthleticDetailsAreShown() async {
        let (vm, _) = await loadedVM(profile(showAthletic: true))
        XCTAssertFalse(vm.showAthleticNotice)
    }

    func testHidesNoteWhenNoticeNeverSet() async {
        let (vm, _) = await loadedVM(profile(noticeAt: nil))
        XCTAssertFalse(vm.showAthleticNotice)
    }

    func testHidesNoteWhenAlreadyDismissedOnServer() async {
        let (vm, _) = await loadedVM(profile(dismissedAt: "2026-12-12T09:00:00Z"))
        XCTAssertFalse(vm.showAthleticNotice)
    }

    func testHidesNoteWhenFamilyTurnsAthleticDetailsBackOn() async {
        let (vm, _) = await loadedVM(profile())
        vm.showAthletic = true
        XCTAssertFalse(vm.showAthleticNotice)
    }

    func testHidesNoteBeforeProfileLoads() {
        let vm = PublicProfileViewModel(service: MockPublicProfileManaging(), authManager: MockAuthManager())
        XCTAssertFalse(vm.showAthleticNotice)
    }

    // MARK: dismiss

    func testDismissSendsOnlyTheDismissFlagAndHidesTheNote() async throws {
        let (vm, mock) = await loadedVM(profile())
        await vm.dismissAthleticNotice()
        XCTAssertFalse(vm.showAthleticNotice)
        XCTAssertNil(vm.athleticNoticeError)
        let payload = try XCTUnwrap(mock.updatedPayloads.last)
        let data = try JSONEncoder().encode(payload)
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["dismiss_athletic_notice"] as? Bool, true)
        XCTAssertEqual(Set(object.keys), ["dismiss_athletic_notice"], "A dismiss must not rewrite the profile")
    }

    func testDismissFailureKeepsTheNoteAndShowsAnError() async {
        let (vm, mock) = await loadedVM(profile())
        mock.errorToThrow = PublicProfileAPIError.server(500)
        await vm.dismissAthleticNotice()
        XCTAssertTrue(vm.showAthleticNotice, "A failed dismiss must not look successful")
        XCTAssertEqual(vm.athleticNoticeError, "Couldn't dismiss this. Try again.")
    }

    func testDismissRetryAfterFailureClearsTheError() async {
        let (vm, mock) = await loadedVM(profile())
        mock.errorToThrow = PublicProfileAPIError.server(500)
        await vm.dismissAthleticNotice()
        mock.errorToThrow = nil
        await vm.dismissAthleticNotice()
        XCTAssertFalse(vm.showAthleticNotice)
        XCTAssertNil(vm.athleticNoticeError)
    }

    func testDismissRetriesOnceAfterExpiredSession() async {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = profile()
        let auth = MockAuthManager()
        auth.user = ParentViewingAthleteFixture.parentUser()
        auth.mockUserToReturn = ParentViewingAthleteFixture.parentUser()
        let vm = PublicProfileViewModel(service: mock, authManager: auth)
        await vm.load()
        mock.errorToThrowOnce = PublicProfileAPIError.unauthorized
        await vm.dismissAthleticNotice()
        XCTAssertFalse(vm.showAthleticNotice)
        XCTAssertEqual(mock.attemptedPayloads.count, 2)
    }

    func testDismissWhoseSessionRefreshFailsKeepsTheNoteAndShowsTheError() async {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = profile()
        let auth = MockAuthManager()
        auth.shouldThrowRefreshError = true
        let vm = PublicProfileViewModel(service: mock, authManager: auth)
        await vm.load()
        mock.errorToThrowOnce = PublicProfileAPIError.unauthorized
        await vm.dismissAthleticNotice()
        XCTAssertTrue(vm.showAthleticNotice)
        XCTAssertEqual(vm.athleticNoticeError, "Couldn't dismiss this. Try again.")
    }

    func testSecondDismissWhileFirstIsInFlightSendsNothingAndReportsInFlight() async {
        let (vm, mock) = await loadedVM(profile())
        var inFlightDuringFirst = false
        mock.onUpdateProfile = { [mock] in
            guard mock.attemptedPayloads.count == 1 else { return }
            inFlightDuringFirst = vm.isDismissingAthleticNotice
            await vm.dismissAthleticNotice()
        }
        await vm.dismissAthleticNotice()
        XCTAssertTrue(inFlightDuringFirst, "The button is disabled off this flag while a dismiss is in flight")
        XCTAssertEqual(mock.attemptedPayloads.count, 1, "A second tap mid-flight must not send a second request")
        XCTAssertFalse(vm.isDismissingAthleticNotice)
    }

    func testDismissTargetsTheSelectedAthleteForAParent() async throws {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = profile()
        let auth = MockAuthManager()
        auth.user = ParentViewingAthleteFixture.parentUser()
        let vm = PublicProfileViewModel(service: mock, authManager: auth, targetUserId: "athlete1")
        await vm.load()
        await vm.dismissAthleticNotice()
        XCTAssertEqual(mock.updatedPayloads.last?.athleteId, "athlete1")
    }

    // MARK: read-only (ios#850, parity with web#2295)

    func testReadOnlyDismissSendsNoWriteAndShowsNoError() async {
        let (vm, mock) = await loadedVM(profile())
        vm.isReadOnly = true
        await vm.dismissAthleticNotice()
        XCTAssertTrue(mock.attemptedPayloads.isEmpty, "A lapsed family's dismiss must not reach the server")
        XCTAssertTrue(vm.showAthleticNotice, "The note stays visible while read-only")
        XCTAssertNil(vm.athleticNoticeError)
        XCTAssertFalse(vm.isDismissingAthleticNotice)
    }

    func testWritableFamilyDismissStillWrites() async {
        let (vm, mock) = await loadedVM(profile())
        vm.isReadOnly = false
        await vm.dismissAthleticNotice()
        XCTAssertEqual(mock.attemptedPayloads.count, 1)
        XCTAssertFalse(vm.showAthleticNotice)
    }

    // MARK: error text contrast

    func testErrorTextMeetsAAContrastOnTheCardInLightAndDark() {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let ratio = Self.contrast(AthleticHiddenNote.errorTextColor, Color.Surface.card, traits)
            XCTAssertGreaterThanOrEqual(ratio, 4.5, "Error caption on the card, style \(style.rawValue): \(ratio)")
        }
    }

    private static func luminance(_ color: Color, _ traits: UITraitCollection) -> Double {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(color).resolvedColor(with: traits).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let linear = [red, green, blue].map { channel -> Double in
            let value = Double(channel)
            return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }

    private static func contrast(_ first: Color, _ second: Color, _ traits: UITraitCollection) -> Double {
        let lumFirst = luminance(first, traits), lumSecond = luminance(second, traits)
        return (max(lumFirst, lumSecond) + 0.05) / (min(lumFirst, lumSecond) + 0.05)
    }
}
