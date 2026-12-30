import XCTest
@testable import TheRecruitingCompass

/// ios#708: each guardian screen names its own action when the service has no server text to show.
@MainActor
final class GuardianFailureCopyTests: XCTestCase {
  nonisolated deinit {}

  private static let tryAgain = "Check your connection and try again."

  private var textlessErrors: [Error] {
    [
      GuardianServiceError.server(-1, message: nil),
      GuardianServiceError.notConfigured,
      NSError(domain: "NSURLErrorDomain", code: -1009, userInfo: [NSLocalizedDescriptionKey: "RAW SYSTEM TEXT"])
    ]
  }

  private func session() -> Session {
    Session(
      accessToken: "t", tokenType: "bearer", expiresIn: 3600,
      expiresAt: Int(Date().timeIntervalSince1970) + 3600, refreshToken: "r",
      user: User(
        id: "u1", email: "player@example.com", emailConfirmedAt: nil, fullName: "Test Player",
        createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .player, dateOfBirth: nil
      )
    )
  }

  func test_status_resend_namesResendingTheConfirmationEmail() async {
    for error in textlessErrors {
      let service = MockGuardianService()
      let auth = MockAuthManager()
      auth.setMockSession(session())
      service.shouldThrowResendError = true
      service.mockErrorToThrow = error
      let sut = GuardianStatusViewModel(guardianService: service, authManager: auth)

      await sut.resend()

      XCTAssertEqual(sut.resendMessage, "Couldn't resend the confirmation email. \(Self.tryAgain)")
    }
  }

  func test_claim_load_namesLoadingTheLink() async {
    for error in textlessErrors {
      let service = MockGuardianService()
      service.shouldThrowResolveClaimError = true
      service.mockErrorToThrow = error
      let sut = GuardianClaimViewModel(
        token: "t", guardianService: service, authManager: MockAuthManager(),
        turnstileTokenProvider: MockTurnstileTokenProvider()
      )

      await sut.load()

      XCTAssertEqual(sut.state, .error("Couldn't load this confirmation link. \(Self.tryAgain)"))
    }
  }

  func test_claim_confirm_namesConfirmingTheAccount() async {
    let guardian = User(
      id: "g1", email: "guardian@example.com", emailConfirmedAt: nil, fullName: "Guardian",
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .parent, dateOfBirth: nil
    )
    let errors: [Error] = textlessErrors + [AuthError.serverError("x")]
    for error in errors {
      let service = MockGuardianService()
      service.mockClaimDetails = GuardianClaimDetails(
        guardianEmail: "guardian@example.com", playerName: "Alex Player",
        playerDateOfBirth: "2011-01-01", playerGraduationYear: 2029, expiresAt: "2026-12-31T00:00:00Z"
      )
      let auth = MockAuthManager()
      let sut = GuardianClaimViewModel(
        token: "t", guardianService: service, authManager: auth,
        turnstileTokenProvider: MockTurnstileTokenProvider()
      )
      await sut.load()
      auth.isAuthenticated = true
      auth.user = guardian
      auth.setMockSession(Session(
        accessToken: "a", tokenType: "bearer", expiresIn: 3600,
        expiresAt: Int(Date().timeIntervalSince1970) + 3600, refreshToken: "r", user: guardian
      ))
      service.shouldThrowAcceptClaimError = true
      service.mockErrorToThrow = error
      sut.consentAccepted = true

      await sut.confirm()

      XCTAssertEqual(sut.errorMessage, "Couldn't confirm this account. \(Self.tryAgain)")
    }
  }

  func test_guardianServerText_stillWinsOverTheFallback() {
    XCTAssertEqual(
      GuardianServiceError.server(403, message: "Sent to a different email.").message(fallback: "fallback"),
      "Sent to a different email."
    )
  }
}
