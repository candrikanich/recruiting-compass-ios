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

  // MARK: - AuthManager fallbacks (error is not an AuthError)

  func test_authManager_login_nonAuthError_namesSignIn() async {
    try? KeychainHelper.shared.delete(forKey: "savedSession")
    let mock = MockSupabaseManager()
    mock.signInResult = .failure(NSError(domain: "Raw", code: 1))
    let sut = AuthManager(supabaseManager: mock, accountProvisioning: MockAccountProvisioning())

    _ = try? await sut.login(email: "a@b.co", password: "password123", captchaToken: "t")

    assertFixedCopy(sut.errorMessage, "Couldn't sign you in. Check your connection and try again.")
  }

  func test_authManager_signup_nonAuthError_namesCreateAccount() async {
    try? KeychainHelper.shared.delete(forKey: "savedSession")
    let mock = MockSupabaseManager()
    mock.signUpResult = .failure(NSError(domain: "Raw", code: 1))
    let sut = AuthManager(supabaseManager: mock, accountProvisioning: MockAccountProvisioning())

    _ = try? await sut.signup(
      email: "a@b.co", password: "password123", fullName: "A B", role: .player,
      familyCode: nil, captchaToken: "t"
    )

    assertFixedCopy(sut.errorMessage, "Couldn't create your account. Check your connection and try again.")
  }

  func test_authManager_establishSession_nonAuthError_namesTheLink() async {
    try? KeychainHelper.shared.delete(forKey: "savedSession")
    let mock = MockSupabaseManager()
    mock.signInWithTokenHashResult = .failure(NSError(domain: "Raw", code: 1))
    let sut = AuthManager(supabaseManager: mock, accountProvisioning: MockAccountProvisioning())

    _ = try? await sut.establishSession(fromTokenHash: "hash")

    assertFixedCopy(
      sut.errorMessage, "Couldn't sign you in with that link. Check your connection and try again."
    )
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
      "Couldn't create the account. Check your connection and try again."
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
      AuthError.serverError("x").errorDescription, "Couldn't reach the server. Try again in a few minutes."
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

  func test_familyAPIClient_genericFailureMessage_namesFamily() {
    assertFixedCopy(
      FamilyAPIClient.genericFailureMessage,
      "Couldn't update your family. Check your connection and try again."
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
