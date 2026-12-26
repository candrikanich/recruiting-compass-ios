import UIKit
import XCTest
@testable import TheRecruitingCompass

/// ios#957: a save that answers after the signed-in account changed touches no other account.
@MainActor
final class AccountChangeSaveTests: AccountChangeTestCase {
  nonisolated deinit {}

  // MARK: - updateUser

  func testUpdateUser_appliesToTheSignedInAccountOnly() async throws {
    let auth = try await signedIn(Self.userA)
    let edited = try XCTUnwrap(auth.user).withProfile(fullName: "Edited", dateOfBirth: nil, profilePhotoUrl: nil)

    auth.updateUser(edited)
    XCTAssertEqual(savedSession?.user.fullName, "Edited")

    try await auth.logout()
    auth.updateUser(edited)
    XCTAssertNil(auth.user)

    try await login(auth, Self.userB)
    auth.updateUser(edited)
    XCTAssertEqual(auth.user?.id, Self.userB)
    XCTAssertEqual(savedSessionUserId, Self.userB)
  }

  // MARK: - Analytics setting

  func testSetting_answeredBeforeAccountChanged_applies() async throws {
    let auth = try await signedIn(Self.userA)
    let (consent, save) = await heldSetting(auth, sharing: false)

    await finish(consent, save)

    XCTAssertEqual(auth.user?.analyticsOptOut, true)
    XCTAssertEqual(savedSession?.user.analyticsOptOut, true)
    XCTAssertTrue(Analytics.isOptedOut)
  }

  func testSetting_answeredUnderAnotherAccount_doesNotTouchIt() async throws {
    let auth = try await signedIn(Self.userA)
    let (consent, save) = await heldSetting(auth, sharing: false)
    try await auth.logout()
    try await login(auth, Self.userB)
    let optOutsBefore = transport.optOutCount

    await finish(consent, save)

    XCTAssertEqual(auth.user?.id, Self.userB)
    XCTAssertEqual(auth.user?.analyticsOptOut, false)
    XCTAssertEqual(savedSessionUserId, Self.userB)
    XCTAssertEqual(transport.optOutCount, optOutsBefore)
  }

  func testSetting_optInAnsweredUnderAnOptedOutAccount_neverOptsIn() async throws {
    let auth = try await signedIn(Self.userA)
    auth.updateUser(try XCTUnwrap(auth.user).withAnalyticsOptOut(true))
    let (consent, save) = await heldSetting(auth, sharing: true)
    try await auth.logout()
    try await login(auth, Self.userB)
    auth.updateUser(try XCTUnwrap(auth.user).withAnalyticsOptOut(true))
    Analytics.applyConsent(optOut: true)
    transport.clearRecordedCalls()

    await finish(consent, save)

    XCTAssertEqual(transport.optInCount, 0)
    XCTAssertTrue(Analytics.isOptedOut)
    XCTAssertEqual(auth.user?.analyticsOptOut, true)
  }

  func testSetting_optInAnsweredWithNobodySignedIn_appliesToNobody() async throws {
    let auth = try await signedIn(Self.userA)
    auth.updateUser(try XCTUnwrap(auth.user).withAnalyticsOptOut(true))
    let (consent, save) = await heldSetting(auth, sharing: true)
    try await auth.logout()
    transport.clearRecordedCalls()

    await finish(consent, save)

    XCTAssertNil(auth.user)
    XCTAssertEqual(transport.optInCount, 0)
  }

  func testSetting_optOutAnsweredWithNobodySignedIn_stillQuietsTheDevice() async throws {
    let auth = try await signedIn(Self.userA)
    let (consent, save) = await heldSetting(auth, sharing: false)
    try await auth.logout()

    await finish(consent, save)

    XCTAssertNil(auth.user)
    XCTAssertTrue(Analytics.isOptedOut)
  }

  func testSetting_answeredAfterSameAccountReturned_applies() async throws {
    let auth = try await signedIn(Self.userA)
    let (consent, save) = await heldSetting(auth, sharing: false)
    try await auth.logout()
    try await login(auth, Self.userA)
    backend.setName(Self.userA, "Renamed")
    _ = try await auth.refreshSession()

    await finish(consent, save)

    XCTAssertEqual(auth.user?.analyticsOptOut, true)
    XCTAssertEqual(auth.user?.fullName, "Renamed", "the older copy of the account was written back")
  }

  // MARK: - Profile and photo

  func testPhotoUpload_answeredAfterAccountChanged_isDropped() async throws {
    let auth = try await signedIn(Self.userA)
    let photos = HeldPhotoService()
    let profile = makeProfile(auth, photos: photos)
    let upload = Task { await profile.uploadPhoto(UIImage()) }
    await assertEntered(photos.gate)
    try await auth.logout()
    try await login(auth, Self.userB)

    photos.gate.open()
    await upload.value

    XCTAssertNil(auth.user?.profilePhotoUrl)
    XCTAssertNil(savedSession?.user.profilePhotoUrl)
  }

  func testPhotoUpload_answeredBeforeAccountChanged_staysWithItsAccount() async throws {
    let auth = try await signedIn(Self.userA)
    let photos = HeldPhotoService()
    photos.gate.open()

    await makeProfile(auth, photos: photos).uploadPhoto(UIImage())
    XCTAssertEqual(savedSession?.user.profilePhotoUrl, photos.url)
    try await auth.logout()
    try await login(auth, Self.userB)

    XCTAssertNil(auth.user?.profilePhotoUrl)
  }

  func testPhotoRemove_answeredAfterAccountChanged_isDropped() async throws {
    let auth = try await signedIn(Self.userA)
    giveAPhoto(auth)
    let photos = HeldPhotoService()
    let profile = makeProfile(auth, photos: photos)
    let removal = Task { await profile.removePhoto() }
    await assertEntered(photos.gate)
    try await auth.logout()
    try await login(auth, Self.userB)
    giveAPhoto(auth)

    photos.gate.open()
    await removal.value

    XCTAssertEqual(auth.user?.profilePhotoUrl, "https://fake.invalid/b.jpg")
    XCTAssertEqual(savedSession?.user.profilePhotoUrl, "https://fake.invalid/b.jpg")
  }

  func testPhotoRemove_sameAccount_applies() async throws {
    let auth = try await signedIn(Self.userA)
    giveAPhoto(auth)
    let photos = HeldPhotoService()
    photos.gate.open()

    await makeProfile(auth, photos: photos).removePhoto()

    XCTAssertNil(auth.user?.profilePhotoUrl)
  }

  func testPersonalInfo_lateSaveNeverReachesTheNextAccountsOwnSave() async throws {
    let auth = try await signedIn(Self.userA)
    let service = HeldProfileService()
    let form = makeProfile(auth, service: service)
    form.fullName = "Name Of A"
    form.dateOfBirth = "2001-01-01"
    let save = Task { await form.savePersonalInfo() }
    await assertEntered(service.gate)
    try await auth.logout()
    try await login(auth, Self.userB)

    service.gate.open()
    await save.value
    let next = makeProfile(auth, service: service)
    next.loadInitialState()
    await next.savePersonalInfo()

    XCTAssertEqual(auth.user?.fullName, "Account B")
    XCTAssertEqual(savedSession?.user.fullName, "Account B")
    XCTAssertEqual(service.saved.last?.name, "Account B")
    XCTAssertEqual(service.saved.last?.dateOfBirth, .some(nil))
  }

  func testPersonalInfo_sameAccount_applies() async throws {
    let auth = try await signedIn(Self.userA)
    let service = HeldProfileService()
    service.gate.open()
    let form = makeProfile(auth, service: service)
    form.fullName = "Edited"

    await form.savePersonalInfo()

    XCTAssertEqual(savedSession?.user.fullName, "Edited")
  }

  // MARK: - Helpers

  private func heldSetting(_ auth: AuthManager, sharing: Bool) async -> (HeldConsentService, Task<Void, Never>) {
    let consent = HeldConsentService()
    let setting = AnalyticsSharingViewModel(authManager: auth, service: consent)
    let save = Task { await setting.setSharing(sharing) }
    await assertEntered(consent.gate)
    return (consent, save)
  }

  private func finish(_ consent: HeldConsentService, _ save: Task<Void, Never>) async {
    consent.gate.open()
    await save.value
  }

  private func assertEntered(_ gate: AsyncGate) async {
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
  }

  private func makeProfile(
    _ auth: AuthManager, service: any ProfileManaging = MockProfileService(), photos: HeldPhotoService? = nil
  ) -> ProfileViewModel {
    ProfileViewModel(profileService: service, photoService: photos ?? HeldPhotoService(), authManager: auth)
  }

  private func giveAPhoto(_ auth: AuthManager) {
    guard let user = auth.user else { return XCTFail("nobody signed in") }
    let url = user.id == Self.userA ? "https://fake.invalid/a.jpg" : "https://fake.invalid/b.jpg"
    auth.updateUser(user.withProfile(fullName: user.fullName, dateOfBirth: user.dateOfBirth, profilePhotoUrl: url))
  }
}

@MainActor
private final class HeldConsentService: AnalyticsConsentManaging {
  nonisolated deinit {}
  let gate = AsyncGate(timeout: .seconds(20))

  func setOptOut(_ optOut: Bool, userId: String) async throws {
    await gate.wait()
  }
}

@MainActor
private final class HeldPhotoService: ProfilePhotoManaging, @unchecked Sendable {
  nonisolated deinit {}
  let gate = AsyncGate(timeout: .seconds(20))
  nonisolated let url = "https://fake.invalid/uploaded.jpg"

  func upload(image: UIImage, userId: String) async throws -> String {
    await gate.wait()
    return url
  }

  func delete(userId: String, currentPhotoURL: String) async throws {
    await gate.wait()
  }

  nonisolated func currentPhotoURL(userId: String) async throws -> String? { nil }
  nonisolated func fullName(userId: String) async throws -> String? { nil }
}

@MainActor
private final class HeldProfileService: ProfileManaging, @unchecked Sendable {
  nonisolated deinit {}
  let gate = AsyncGate(timeout: .seconds(20))
  private(set) var saved: [(name: String, dateOfBirth: String?)] = []

  func updatePersonalInfo(fullName: String, dateOfBirth: String?) async throws {
    saved.append((fullName, dateOfBirth))
    await gate.wait()
  }

  nonisolated func changeEmail(newEmail: String, currentPassword: String) async throws {}
  nonisolated func changePassword(currentPassword: String, newPassword: String) async throws {}
  nonisolated func getDeletionStatus() async throws -> Date? { nil }
  nonisolated func requestDeletion() async throws {}
  nonisolated func cancelDeletion() async throws {}
  nonisolated func requestDataExport() async throws -> URL { URL(fileURLWithPath: "/dev/null") }
}
