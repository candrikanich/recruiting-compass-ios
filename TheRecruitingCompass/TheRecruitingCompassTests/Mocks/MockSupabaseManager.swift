import Foundation
import Helpers
@testable import TheRecruitingCompass

final class MockSupabaseManager: SupabaseManaging {
  var currentUserMetadataResult: [String: AnyJSON]?

  func currentUserMetadata() async -> [String: AnyJSON]? {
    currentUserMetadataResult
  }
  var currentAuthUserIdResult: String?
  func currentAuthUserId() async throws -> String? { currentAuthUserIdResult }
  var currentAccountTokenResult: Result<AccountToken, Error> = .failure(AuthError.networkError("Mock: not configured"))
  func currentAccountToken() async throws -> AccountToken { try currentAccountTokenResult.get() }
  var setSessionError: Error?
  var signInResult: Result<(user: User, session: Session), Error> = .failure(AuthError.networkError("Mock: not configured"))
  var signUpResult: Result<(user: User, session: Session?), Error> = .failure(AuthError.networkError("Mock: not configured"))
  var signInWithTokenHashResult: Result<(user: User, session: Session), Error> = .failure(AuthError.networkError("Mock: not configured"))
  var signOutError: Error?
  var currentSessionResult: Session?
  var currentSessionError: Error?
  /// Set to hold a call while a test changes the account.
  var currentSessionGate: AsyncGate?
  var signOutGate: AsyncGate?
  private(set) var getCurrentSessionCallCount = 0
  var resendVerificationEmailError: Error?
  var resetPasswordError: Error?
  var updatePasswordError: Error?

  private(set) var restoredRefreshTokens: [String] = []

  func setSession(accessToken: String, refreshToken: String) async throws {
    restoredRefreshTokens.append(refreshToken)
    if let error = setSessionError { throw error }
  }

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
    await signOutGate?.wait()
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
