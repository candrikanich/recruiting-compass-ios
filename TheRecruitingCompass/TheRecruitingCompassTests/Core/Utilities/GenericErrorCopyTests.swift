import XCTest
@testable import TheRecruitingCompass

/// ios#708: failure copy names the action that failed and the next step (voice guide), never a generic
/// "Something went wrong / Please try again".
@MainActor
final class GenericErrorCopyTests: XCTestCase {
  nonisolated deinit {}

  private static let retired = ["Something went wrong", "An unexpected error occurred", "Please try again."]

  private func assertFixedCopy(
    _ message: String?, _ expected: String, file: StaticString = #filePath, line: UInt = #line
  ) {
    XCTAssertEqual(message, expected, file: file, line: line)
    for phrase in Self.retired {
      XCTAssertFalse(message?.contains(phrase) ?? false, "still contains \"\(phrase)\"", file: file, line: line)
    }
  }

  // MARK: - AuthManager fallbacks

  /// What `SupabaseManager` really throws (`serverError`, `unknown`) plus a bare transport error.
  private var thrownByProduction: [Error] {
    [
      AuthError.serverError("Failed to update password"),
      AuthError.unknown(URLError(.badServerResponse)),
      NSError(domain: "Raw", code: 1)
    ]
  }

  private func makeAuthManager(_ mock: MockSupabaseManager) -> AuthManager {
    try? KeychainHelper.shared.delete(forKey: "savedSession")
    return AuthManager(supabaseManager: mock, accountProvisioning: MockAccountProvisioning())
  }

  func test_authManager_login_namesSignIn() async {
    for error in thrownByProduction {
      let mock = MockSupabaseManager()
      mock.signInResult = .failure(error)
      let sut = makeAuthManager(mock)

      _ = try? await sut.login(email: "a@b.co", password: "password123", captchaToken: "t")

      assertFixedCopy(sut.errorMessage, "Couldn't sign you in. Check your connection and try again.")
    }
  }

  func test_authManager_login_specificAuthError_keepsItsOwnCopy() async {
    let mock = MockSupabaseManager()
    mock.signInResult = .failure(AuthError.invalidCredentials)
    let sut = makeAuthManager(mock)

    _ = try? await sut.login(email: "a@b.co", password: "password123", captchaToken: "t")

    XCTAssertEqual(sut.errorMessage, "Invalid email or password")
  }

  func test_authManager_signup_namesCreateAccount() async {
    for error in thrownByProduction {
      let mock = MockSupabaseManager()
      mock.signUpResult = .failure(error)
      let sut = makeAuthManager(mock)

      _ = try? await sut.signup(
        email: "a@b.co", password: "password123", fullName: "A B", role: .player,
        familyCode: nil, captchaToken: "t"
      )

      assertFixedCopy(sut.errorMessage, "Couldn't create your account. Check your connection and try again.")
    }
  }

  func test_authManager_establishSession_namesTheLink() async {
    for error in thrownByProduction {
      let mock = MockSupabaseManager()
      mock.signInWithTokenHashResult = .failure(error)
      let sut = makeAuthManager(mock)

      _ = try? await sut.establishSession(fromTokenHash: "hash")

      assertFixedCopy(
        sut.errorMessage, "Couldn't sign you in with that link. Check your connection and try again."
      )
    }
  }

  func test_authManager_refreshSession_namesRefreshingTheSession() async {
    for error in thrownByProduction {
      let mock = MockSupabaseManager()
      mock.currentSessionError = error
      let sut = makeAuthManager(mock)

      _ = try? await sut.refreshSession()

      assertFixedCopy(sut.errorMessage, "Couldn't refresh your session. Check your connection and try again.")
    }
  }

  func test_authManager_refreshSession_noSession_namesRefreshingTheSession() async {
    let mock = MockSupabaseManager()
    mock.currentSessionResult = nil
    let sut = makeAuthManager(mock)

    _ = try? await sut.refreshSession()

    assertFixedCopy(sut.errorMessage, "Couldn't refresh your session. Check your connection and try again.")
  }

  func test_authManager_resendVerificationEmail_namesResending() async {
    for error in thrownByProduction {
      let mock = MockSupabaseManager()
      mock.resendVerificationEmailError = error
      let sut = makeAuthManager(mock)

      _ = try? await sut.resendVerificationEmail(email: "a@b.co", captchaToken: "t")

      assertFixedCopy(
        sut.errorMessage, "Couldn't resend the verification email. Check your connection and try again."
      )
    }
  }

  func test_authManager_resetPassword_namesSendingTheResetEmail() async {
    for error in thrownByProduction {
      let mock = MockSupabaseManager()
      mock.resetPasswordError = error
      let sut = makeAuthManager(mock)

      _ = try? await sut.resetPasswordForEmail(email: "a@b.co", captchaToken: "t")

      assertFixedCopy(sut.errorMessage, "Couldn't send the reset email. Check your connection and try again.")
    }
  }

  func test_authManager_updatePassword_namesUpdatingThePassword() async {
    for error in thrownByProduction {
      let mock = MockSupabaseManager()
      mock.updatePasswordError = error
      let sut = makeAuthManager(mock)

      _ = try? await sut.updatePassword(newPassword: "password123")

      assertFixedCopy(sut.errorMessage, "Couldn't update your password. Check your connection and try again.")
    }
  }

  // MARK: - Service error descriptions

  func test_emailVerificationServiceError_descriptionsNameTheAction() {
    assertFixedCopy(
      EmailVerificationServiceError.notConfigured.errorDescription,
      "Couldn't reach the server. Check your connection and try again."
    )
    assertFixedCopy(
      EmailVerificationServiceError.server(500, message: nil).errorDescription,
      "Couldn't send the verification email. Check your connection and try again."
    )
  }

  func test_guardianServiceError_descriptionsNameTheAction() {
    assertFixedCopy(
      GuardianServiceError.notConfigured.errorDescription,
      "Couldn't reach the server. Check your connection and try again."
    )
    assertFixedCopy(
      GuardianServiceError.server(500, message: nil).errorDescription,
      "That didn't work. Check your connection and try again."
    )
  }

  // MARK: - AuthError

  func test_authError_unknownRawError_isFixedCopy() {
    let raw = NSError(domain: "NSURLErrorDomain", code: -1, userInfo: [
      NSLocalizedDescriptionKey: "The operation couldn't be completed. (NSURLErrorDomain error -1.)"
    ])
    assertFixedCopy(
      AuthError.unknown(raw).errorDescription,
      "That didn't work. Check your connection and try again."
    )
  }

  func test_authError_captchaServerAndRateLimit_copy() {
    assertFixedCopy(AuthError.captchaFailed.errorDescription, "Couldn't verify you're human. Try the check again.")
    assertFixedCopy(
      AuthError.serverError("x").errorDescription, "That didn't work on our end. Try again in a few minutes."
    )
    assertFixedCopy(
      AuthError.tooManyAttempts(retryAfter: nil).errorDescription,
      "Too many login attempts. Wait a few minutes, then try again."
    )
  }

  func test_authError_tooManyAttempts_keepsConcreteWaitTime() {
    XCTAssertEqual(
      AuthError.tooManyAttempts(retryAfter: "in 5 minutes").errorDescription,
      "Too many login attempts. Please try again in 5 minutes"
    )
  }

  // MARK: - Shared helpers

  func test_userFacingMessage_timeout_namesTheProblemAndNextStep() {
    assertFixedCopy(
      userFacingMessage(for: URLError(.timedOut), fallback: "fallback"),
      "That took too long. Check your connection and try again."
    )
  }

  func test_familyAPIClient_genericFailureMessage_isNeutral() {
    assertFixedCopy(
      FamilyAPIClient.genericFailureMessage,
      "That didn't work. Check your connection and try again."
    )
  }
}

/// Core, Shared and Family hold no generic fallback copy (ios#708). Other features are separate slices of #585.
final class GenericErrorCopySourceGuardTests: XCTestCase {
  private static var appRoot: URL {
    URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("TheRecruitingCompass")
  }

  private static let guardedDirectories = ["Core", "Shared", "Features/Family"]

  func test_guardedSourceHasNoGenericFallbackCopy() throws {
    let pattern = try NSRegularExpression(pattern: #"Something went wrong|Please try again\.?""#)
    var scanned = 0
    var offenders: [String] = []
    for directory in Self.guardedDirectories {
      let root = Self.appRoot.appendingPathComponent(directory)
      let files = try XCTUnwrap(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
        .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
      for file in files {
        scanned += 1
        let text = try String(contentsOf: file, encoding: .utf8)
        for (index, line) in text.components(separatedBy: "\n").enumerated()
        where pattern.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil {
          offenders.append("\(file.lastPathComponent):\(index + 1)")
        }
      }
    }
    XCTAssertGreaterThan(scanned, 50, "source roots not found under \(Self.appRoot.path)")
    XCTAssertEqual(offenders, [])
  }
}
