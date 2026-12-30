import Foundation
@testable import TheRecruitingCompass

final class MockGuardianService: GuardianManaging, @unchecked Sendable {
  var signupMinorCallCount = 0
  var fetchStatusCallCount = 0
  var resendCallCount = 0
  var resolveClaimCallCount = 0
  var acceptClaimCallCount = 0

  var shouldThrowSignupMinorError = false
  var shouldThrowFetchStatusError = false
  var shouldThrowResendError = false
  var shouldThrowResolveClaimError = false
  var shouldThrowAcceptClaimError = false

  var mockErrorToThrow: Error = GuardianServiceError.server(500, message: "Mock error")

  var mockSignupMinorResult = SignupMinorResult(
    ok: true, guardianEmail: "guardian@example.com", guardianEmailSent: true, tokenHash: "mock-token-hash")
  var mockStatus = GuardianStatus(locked: false, guardianEmailMasked: nil, expiresAt: nil, status: nil)
  var mockClaimDetails = GuardianClaimDetails(
    guardianEmail: "guardian@example.com", playerName: "Test Player",
    playerDateOfBirth: nil, playerGraduationYear: nil, expiresAt: "2026-12-31T00:00:00Z")
  var mockAcceptResult = GuardianClaimAcceptResult(success: true, familyUnitId: "family-1")

  private(set) var capturedSignupMinorEmail: String?
  private(set) var capturedSignupMinorGuardianEmail: String?
  private(set) var capturedResolveClaimToken: String?
  private(set) var capturedAcceptClaimToken: String?
  private(set) var capturedResendEmails: [String?] = []
  private(set) var capturedAcceptClaimConsents: [Bool] = []

  private(set) var capturedSignupMinorGraduationYear: Int?
  private(set) var capturedSignupMinorPrimarySport: String?

  var mockConfirmations = PendingConfirmations(athletes: [], emailVerified: true)
  var fetchConfirmationsError: Error?
  var confirmError: Error?
  var onFetchConfirmations: (() async -> Void)?
  var onConfirm: (() async -> Void)?
  private(set) var fetchConfirmationsCallCount = 0
  private(set) var capturedConfirmations: [(playerId: String, consentAccepted: Bool)] = []

  func fetchPendingConfirmations(accessToken: String) async throws -> PendingConfirmations {
    fetchConfirmationsCallCount += 1
    let answer = mockConfirmations
    let failure = fetchConfirmationsError
    await onFetchConfirmations?()
    if let failure { throw failure }
    return answer
  }

  func confirmAthlete(accessToken: String, playerId: String, consentAccepted: Bool) async throws {
    capturedConfirmations.append((playerId, consentAccepted))
    await onConfirm?()
    if let confirmError { throw confirmError }
  }

  func signupMinor(
    email: String, password: String, firstName: String, lastName: String,
    dateOfBirth: String, guardianEmail: String?, captchaToken: String?,
    graduationYear: Int?, primarySport: String?, gender: String?, zipCode: String?
  ) async throws -> SignupMinorResult {
    signupMinorCallCount += 1
    capturedSignupMinorEmail = email
    capturedSignupMinorGuardianEmail = guardianEmail
    capturedSignupMinorGraduationYear = graduationYear
    capturedSignupMinorPrimarySport = primarySport
    if shouldThrowSignupMinorError { throw mockErrorToThrow }
    return mockSignupMinorResult
  }

  var onFetchStatus: (() -> Void)?
  var onResend: (() -> Void)?
  var resendDelay: Duration?

  func fetchStatus(accessToken: String) async throws -> GuardianStatus {
    onFetchStatus?()
    fetchStatusCallCount += 1
    if shouldThrowFetchStatusError { throw mockErrorToThrow }
    return mockStatus
  }

  func resend(accessToken: String, guardianEmail: String?) async throws {
    resendCallCount += 1
    capturedResendEmails.append(guardianEmail)
    onResend?()
    if let resendDelay { try await Task.sleep(for: resendDelay) }
    if shouldThrowResendError { throw mockErrorToThrow }
  }

  func resolveClaim(token: String) async throws -> GuardianClaimDetails {
    resolveClaimCallCount += 1
    capturedResolveClaimToken = token
    if shouldThrowResolveClaimError { throw mockErrorToThrow }
    return mockClaimDetails
  }

  func acceptClaim(token: String, accessToken: String, consentAccepted: Bool) async throws -> GuardianClaimAcceptResult {
    acceptClaimCallCount += 1
    capturedAcceptClaimConsents.append(consentAccepted)
    capturedAcceptClaimToken = token
    if shouldThrowAcceptClaimError { throw mockErrorToThrow }
    return mockAcceptResult
  }
}
