import Foundation
import Helpers
@testable import TheRecruitingCompass

final class MockSupabaseManager: SupabaseManaging {
  var currentUserMetadataResult: [String: AnyJSON]?

  func currentUserMetadata() async -> [String: AnyJSON]? {
    currentUserMetadataResult
  }
  var setSessionError: Error?
  var signInResult: Result<(user: User, session: Session), Error> = .failure(AuthError.networkError("Mock: not configured"))
  var signUpResult: Result<(user: User, session: Session?), Error> = .failure(AuthError.networkError("Mock: not configured"))
  var signInWithTokenHashResult: Result<(user: User, session: Session), Error> = .failure(AuthError.networkError("Mock: not configured"))
  var signOutError: Error?
  var currentSessionResult: Session?
  var currentSessionError: Error?
  /// Set to hold `getCurrentSession()` while a test changes the account.
  var currentSessionGate: AsyncGate?
  private(set) var getCurrentSessionCallCount = 0
  var resendVerificationEmailError: Error?
  var resetPasswordError: Error?
  var updatePasswordError: Error?

  func setSession(accessToken: String, refreshToken: String) async throws -> String {
    if let error = setSessionError { throw error }
    return refreshToken
  }

  func replaceSession(holding stale: String, with current: Session?) async {}

  private(set) var capturedSignInCaptchaToken: String?
  private(set) var capturedSignUpCaptchaToken: String?
  private(set) var capturedSignUpSkipVerificationEmail: Bool?
  private(set) var capturedResetPasswordCaptchaToken: String?
  private(set) var capturedResendVerificationCaptchaToken: String?

  func signIn(email: String, password: String, captchaToken: String) async throws -> (user: User, session: Session) {
    capturedSignInCaptchaToken = captchaToken
    return try signInResult.get()
  }

  private(set) var capturedSignInWithTokenHash: String?

  func signInWithTokenHash(_ tokenHash: String) async throws -> (user: User, session: Session) {
    capturedSignInWithTokenHash = tokenHash
    return try signInWithTokenHashResult.get()
  }

  private(set) var capturedSignUpDateOfBirth: String?
  private(set) var capturedSignUpGraduationYear: Int?
  private(set) var capturedSignUpPrimarySport: String?
  private(set) var capturedSignUpGender: String?
  private(set) var capturedSignUpZipCode: String?
  private(set) var capturedSignUpMarketingEmailOptIn: Bool?

  func signUp(
    email: String,
    password: String,
    fullName: String,
    role: UserRole,
    familyCode: String?,
    dateOfBirth: String?,
    graduationYear: Int?,
    primarySport: String?,
    gender: String?,
    zipCode: String?,
    captchaToken: String,
    skipVerificationEmail: Bool,
    marketingEmailOptIn: Bool?
  ) async throws -> (user: User, session: Session?) {
    capturedSignUpMarketingEmailOptIn = marketingEmailOptIn
    capturedSignUpDateOfBirth = dateOfBirth
    capturedSignUpGraduationYear = graduationYear
    capturedSignUpPrimarySport = primarySport
    capturedSignUpGender = gender
    capturedSignUpZipCode = zipCode
    capturedSignUpCaptchaToken = captchaToken
    capturedSignUpSkipVerificationEmail = skipVerificationEmail
    return try signUpResult.get()
  }

  func signOut() async throws {
    if let error = signOutError { throw error }
  }

  func getCurrentSession() async throws -> Session? {
    getCurrentSessionCallCount += 1
    await currentSessionGate?.wait()
    if let error = currentSessionError { throw error }
    return currentSessionResult
  }

  func resendVerificationEmail(email: String, captchaToken: String) async throws {
    capturedResendVerificationCaptchaToken = captchaToken
    if let error = resendVerificationEmailError { throw error }
  }

  func resetPasswordForEmail(email: String, captchaToken: String) async throws {
    capturedResetPasswordCaptchaToken = captchaToken
    if let error = resetPasswordError { throw error }
  }

  func updatePassword(newPassword: String) async throws {
    if let error = updatePasswordError { throw error }
  }
}
