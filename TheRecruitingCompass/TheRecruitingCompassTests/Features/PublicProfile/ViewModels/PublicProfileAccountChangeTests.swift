import XCTest
@testable import TheRecruitingCompass

/// ios#957: a rejected request is retried only for the account that sent it.
@MainActor
final class PublicProfileAccountChangeTests: AccountChangeTestCase {
  nonisolated deinit {}

  private var auth: AuthManager!

  // MARK: - Save

  func testSave_sameAccount_isRetriedAndSaves() async throws {
    let (profile, service) = try await editor()
    service.rejections = 1

    await profile.save()

    XCTAssertEqual(service.sentBy, [Self.userA, Self.userA])
    XCTAssertNil(profile.saveError)
    XCTAssertTrue(auth.isAuthenticated)
  }

  func testSave_sameAccount_showsTheRetrysError() async throws {
    let (profile, service) = try await editor()
    service.rejections = 1
    service.errorAfterRejections = PublicProfileAPIError.slugTaken

    await profile.save()

    XCTAssertEqual(profile.slugError, "That custom URL is already taken.")
  }

  func testSave_refreshOvertakenByAnotherAccount_isNotRetried() async throws {
    let (profile, service) = try await editor()
    service.rejections = 1
    backend.hold(.profileRow)
    let save = Task { await profile.save() }
    await waitForHeld(.profileRow)
    try await switchToB()

    backend.release(.profileRow)
    await save.value

    assertSentOnce(service, profile)
  }

  func testSave_refreshFailingAfterAnotherAccountSignedIn_isNotRetried() async throws {
    backend.tokenLifetime = 5
    let (profile, service) = try await editor()
    backend.tokenRefreshFails = true
    // The renewal before the first send fails too, so that send falls back to the saved token.
    let save = try await heldRejection(service) { await profile.save() }
    backend.hold(.tokenRefresh)
    service.gate?.open()
    await waitForHeld(.tokenRefresh)
    backend.tokenLifetime = 3600
    try await switchToB()

    backend.release(.tokenRefresh)
    await save.value

    assertSentOnce(service, profile)
  }

  func testSave_anotherAccountSignedInDuringTheRenewalBeforeSending_carriesNeitherToken() async throws {
    backend.tokenLifetime = 5
    let (profile, service) = try await editor()
    backend.tokenRefreshFails = true
    backend.hold(.tokenRefresh)
    let save = Task { await profile.save() }
    await waitForHeld(.tokenRefresh)
    backend.tokenLifetime = 3600
    try await switchToB()

    backend.release(.tokenRefresh)
    await save.value

    XCTAssertEqual(service.sentBy, ["nobody"])
  }

  func testSave_rejectionAnsweredAfterAnotherAccountSignedIn_isNotRetried() async throws {
    let (profile, service) = try await editor()
    let save = try await heldRejection(service) { await profile.save() }
    try await switchToB()

    service.gate?.open()
    await save.value

    assertSentOnce(service, profile)
  }

  func testSave_retryFailingAfterAnotherAccountSignedIn_showsNothing() async throws {
    let (profile, service) = try await editor()
    service.rejections = 1
    service.errorAfterRejections = PublicProfileAPIError.slugTaken
    service.retryGate = AsyncGate(timeout: .seconds(20))
    let save = Task { await profile.save() }
    let entered = await service.retryGate?.untilEntered()
    XCTAssertEqual(entered, true)
    try await switchToB()

    service.retryGate?.open()
    await save.value

    XCTAssertNil(profile.slugError)
    XCTAssertNil(profile.saveError)
  }

  func testPublish_notRetried_isNotShownAsPublished() async throws {
    let (profile, service) = try await editor(published: false)
    profile.isPublished = true
    let publish = try await heldRejection(service) { await profile.setPublished(true) }
    try await switchToB()

    service.gate?.open()
    await publish.value

    XCTAssertEqual(service.sentBy, [Self.userA])
    XCTAssertEqual(profile.profile?.isPublished, false)
  }

  // MARK: - The other retried requests

  func testUnpublish_sameAccount_isRetried() async throws {
    let (profile, service) = try await editor()
    service.rejections = 1
    profile.isPublished = false

    await profile.setPublished(false)

    XCTAssertEqual(service.sentBy, [Self.userA, Self.userA])
    XCTAssertEqual(profile.profile?.isPublished, false)
  }

  func testUnpublish_rejectionAnsweredAfterAnotherAccountSignedIn_isNotRetried() async throws {
    let (profile, service) = try await editor()
    profile.isPublished = false
    let unpublish = try await heldRejection(service) { await profile.setPublished(false) }
    try await switchToB()

    service.gate?.open()
    await unpublish.value

    XCTAssertEqual(service.sentBy, [Self.userA])
    XCTAssertNil(profile.publishError)
  }

  func testUnpublish_refreshOvertakenByAnotherAccount_showsNothing() async throws {
    let (profile, service) = try await editor()
    service.rejections = 1
    profile.isPublished = false
    backend.hold(.profileRow)
    let unpublish = Task { await profile.setPublished(false) }
    await waitForHeld(.profileRow)
    try await switchToB()

    backend.release(.profileRow)
    await unpublish.value

    XCTAssertEqual(service.sentBy, [Self.userA])
    XCTAssertNil(profile.publishError)
  }

  func testDismissNotice_rejectionAnsweredAfterAnotherAccountSignedIn_isNotRetried() async throws {
    let (profile, service) = try await editor()
    let dismiss = try await heldRejection(service) { await profile.dismissAthleticNotice() }
    try await switchToB()

    service.gate?.open()
    await dismiss.value

    XCTAssertEqual(service.sentBy, [Self.userA])
    XCTAssertNil(profile.athleticNoticeError)
  }

  func testLoad_rejectionAnsweredAfterAnotherAccountSignedIn_isNotRetried() async throws {
    let (profile, service) = try await editor()
    service.fetches = []
    let load = try await heldRejection(service) { await profile.load(includeSchools: false) }
    try await switchToB()

    service.gate?.open()
    await load.value

    XCTAssertEqual(service.fetches, [Self.userA])
  }

  func testResend_rejectionAnsweredAfterAnotherAccountSignedIn_isNotRetried() async throws {
    auth = try await signedIn(Self.userA)
    let service = HeldVerificationService()
    let banner = EmailVerificationBannerViewModel(emailVerificationService: service, authManager: auth)
    let resend = Task { await banner.resend() }
    let entered = await service.gate.untilEntered()
    XCTAssertTrue(entered)
    try await switchToB()

    service.gate.open()
    await resend.value

    XCTAssertEqual(service.sentBy, [Self.userA])
    XCTAssertNil(banner.resendMessage)
  }

  func testResend_refreshOvertakenByAnotherAccount_showsNothing() async throws {
    auth = try await signedIn(Self.userA)
    let service = HeldVerificationService()
    service.gate.open()
    let banner = EmailVerificationBannerViewModel(emailVerificationService: service, authManager: auth)
    backend.hold(.profileRow)
    let resend = Task { await banner.resend() }
    await waitForHeld(.profileRow)
    try await switchToB()

    backend.release(.profileRow)
    await resend.value

    XCTAssertEqual(service.sentBy, [Self.userA])
    XCTAssertNil(banner.resendMessage)
  }

  // MARK: - Helpers

  private func editor(
    published: Bool = true
  ) async throws -> (PublicProfileViewModel, RejectingProfileService) {
    auth = try await signedIn(Self.userA)
    let service = RejectingProfileService(published: published)
    let profile = PublicProfileViewModel(service: service, authManager: auth)
    await profile.load(includeSchools: false)
    return (profile, service)
  }

  private func switchToB() async throws {
    try await auth.logout()
    try await login(auth, Self.userB)
  }

  /// Starts a request whose rejection stays unanswered until the gate opens.
  private func heldRejection(
    _ service: RejectingProfileService, _ request: @escaping @MainActor () async -> Void
  ) async throws -> Task<Void, Never> {
    service.rejections = 1
    service.gate = AsyncGate(timeout: .seconds(20))
    let task = Task { await request() }
    let entered = await service.gate?.untilEntered()
    XCTAssertEqual(entered, true)
    return task
  }

  private func assertSentOnce(
    _ service: RejectingProfileService, _ profile: PublicProfileViewModel,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    XCTAssertEqual(service.sentBy, [Self.userA], file: file, line: line)
    XCTAssertNil(profile.saveError, file: file, line: line)
    XCTAssertNil(profile.slugError, file: file, line: line)
  }
}

private func account(of token: String?) -> String {
  var payload = (token?.split(separator: ".").dropFirst().first).map(String.init) ?? ""
  payload = payload.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
  while payload.count % 4 != 0 { payload += "=" }
  let claims = Data(base64Encoded: payload).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
  return claims?["sub"] as? String ?? "nobody"
}

/// Rejects the first `rejections` requests as unauthorized and records whose token each one carried.
@MainActor
private final class RejectingProfileService: PublicProfileManaging, @unchecked Sendable {
  nonisolated deinit {}
  var rejections = 0
  var errorAfterRejections: Error?
  var gate: AsyncGate?
  var retryGate: AsyncGate?
  var fetches: [String] = []
  private(set) var sentBy: [String] = []
  private let published: Bool

  init(published: Bool) { self.published = published }

  private func answer() async throws {
    if rejections > 0 {
      rejections -= 1
      await gate?.wait()
      throw PublicProfileAPIError.unauthorized
    }
    await retryGate?.wait()
    if let errorAfterRejections { throw errorAfterRejections }
  }

  func fetchProfile(athleteId: String?, accessToken: String?) async throws -> PlayerProfile? {
    fetches.append(account(of: accessToken))
    if rejections > 0 { try await answer() }
    return PlayerProfile(
      id: "p1", userId: "u1", familyUnitId: "f1", hashSlug: "ab12cd",
      isPublished: published, bio: "hi", headerColor: "blue", createdAt: "", updatedAt: ""
    )
  }

  func updateProfile(_ payload: UpdateProfilePayload, accessToken: String?) async throws {
    sentBy.append(account(of: accessToken))
    try await answer()
  }

  nonisolated func fetchTrackingLink(
    coachId: String, athleteId: String?, accessToken: String?
  ) async throws -> ProfileTrackingLink? { nil }

  nonisolated func createTrackingLink(
    coachId: String, athleteId: String?, accessToken: String?
  ) async throws -> ProfileTrackingLink { throw PublicProfileAPIError.unauthorized }
}

@MainActor
private final class HeldVerificationService: EmailVerificationManaging, @unchecked Sendable {
  nonisolated deinit {}
  let gate = AsyncGate(timeout: .seconds(20))
  private(set) var sentBy: [String] = []

  func resend(accessToken: String) async throws {
    sentBy.append(account(of: accessToken))
    guard sentBy.count == 1 else { return }
    await gate.wait()
    throw EmailVerificationServiceError.server(401, message: nil)
  }
}
