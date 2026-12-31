#if DEBUG
import SwiftUI

/// Debug-only launch target (`--guardian-claim-gallery signedIn|signedOut`): the real guardian claim screen over a
/// made-up claim. The claim service is a stand-in and the captcha always fails, so signing in or up stops before the
/// real `AuthManager` is called and nothing reaches a backend. Compiled out of Release.
/// `--guardian-claim-long-name` swaps in a very long athlete name.
/// `parent|parentUnverified` instead shows the dashboard's confirm-your-athlete prompt over two made-up athletes.
struct GuardianClaimGalleryApp: App {
  @State private var viewModel = Self.makeViewModel()
  @State private var confirmations = Self.makeConfirmationViewModel()

  private static var scenario: String? {
    LaunchEnvironment.guardianClaimGalleryScenario(arguments: ProcessInfo.processInfo.arguments)
  }

  var body: some Scene {
    WindowGroup {
      if Self.scenario?.hasPrefix("parent") == true {
        ScrollView {
          AthleteConfirmationBanner(viewModel: confirmations)
        }
        .task { await confirmations.load() }
      } else {
        GuardianClaimView(viewModel: viewModel)
          .environment(AuthManager.shared)
      }
    }
  }

  private static func makeConfirmationViewModel() -> AthleteConfirmationViewModel {
    AthleteConfirmationViewModel(
      guardianService: GalleryGuardianService(
        playerName: "Alex Athlete", guardianEmail: guardianEmail, emailVerified: scenario != "parentUnverified"),
      emailVerificationService: GalleryVerificationService(), authManager: AuthManager.shared)
  }

  private static let guardianEmail = "guardian@example.com"

  private static func makeViewModel() -> GuardianClaimViewModel {
    let arguments = ProcessInfo.processInfo.arguments
    let auth = AuthManager.shared
    if scenario != "signedOut" {
      let user = User(
        id: "gallery", email: guardianEmail, emailConfirmedAt: nil, fullName: "Pat Guardian",
        createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .parent, dateOfBirth: nil)
      auth.user = user
      auth.session = Session(
        accessToken: "gallery", tokenType: "bearer", expiresIn: 3600,
        expiresAt: Int(Date().timeIntervalSince1970) + 3600, refreshToken: "gallery", user: user)
      auth.isAuthenticated = true
    }
    let name = arguments.contains("--guardian-claim-long-name")
      ? "Maximiliana-Persephone Vanderschoot-Oyelaran Castellanos III" : "Alex Athlete"
    return GuardianClaimViewModel(
      token: "gallery", guardianService: GalleryGuardianService(playerName: name, guardianEmail: guardianEmail),
      authManager: auth, turnstileTokenProvider: GalleryTurnstile())
  }
}

/// The first confirmation fails, so a retry can be driven; a confirmation without consent always fails.
private final class GalleryGuardianService: GuardianManaging, @unchecked Sendable {
  private let playerName: String
  private let guardianEmail: String
  private let emailVerified: Bool
  private var acceptAttempts = 0

  init(playerName: String, guardianEmail: String, emailVerified: Bool = true) {
    self.playerName = playerName
    self.guardianEmail = guardianEmail
    self.emailVerified = emailVerified
  }

  func resolveClaim(token: String) async throws -> GuardianClaimDetails {
    GuardianClaimDetails(
      guardianEmail: guardianEmail, playerName: playerName, playerDateOfBirth: nil, playerGraduationYear: 2029,
      expiresAt: "2030-01-01T00:00:00Z")
  }

  func acceptClaim(token: String, accessToken: String, consentAccepted: Bool) async throws -> GuardianClaimAcceptResult {
    acceptAttempts += 1
    guard consentAccepted else { throw GuardianServiceError.server(400, message: "Sent without consent.") }
    guard acceptAttempts > 1 else { throw GuardianServiceError.server(500, message: "That didn't work. Try again.") }
    return GuardianClaimAcceptResult(success: true, familyUnitId: nil)
  }

  func fetchPendingConfirmations(accessToken: String) async throws -> PendingConfirmations {
    PendingConfirmations(
      athletes: [.init(id: "a1", name: playerName), .init(id: "a2", name: "Sam Sample")],
      emailVerified: emailVerified)
  }

  func confirmAthlete(accessToken: String, playerId: String, consentAccepted: Bool) async throws {
    acceptAttempts += 1
    guard consentAccepted, acceptAttempts > 1 else { throw GuardianServiceError.server(500, message: nil) }
  }

  func signupMinor(
    email: String, password: String, firstName: String, lastName: String,
    dateOfBirth: String, guardianEmail: String?, captchaToken: String?,
    graduationYear: Int?, primarySport: String?, gender: String?, zipCode: String?
  ) async throws -> SignupMinorResult {
    throw GuardianServiceError.notConfigured
  }

  func fetchStatus(accessToken: String) async throws -> GuardianStatus {
    throw GuardianServiceError.notConfigured
  }

  func resend(accessToken: String, guardianEmail: String?) async throws {
    throw GuardianServiceError.notConfigured
  }
}

private struct GalleryVerificationService: EmailVerificationManaging {
  func resend(accessToken: String) async throws {}
}

private final class GalleryTurnstile: TurnstileTokenProviding {
  func getToken() async throws -> String { throw AuthError.networkError("No sign-in in the gallery") }
}
#endif
