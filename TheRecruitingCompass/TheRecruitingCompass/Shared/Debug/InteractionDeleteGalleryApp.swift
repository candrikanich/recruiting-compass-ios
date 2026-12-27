#if DEBUG
import SwiftUI

/// Debug-only launch target (`--interaction-delete-gallery`): the real `InteractionDetailView` over a stub service whose
/// delete always fails, signed in as the interaction's owner, so UI tests exercise the failed-delete alert without a
/// backend or a real sign-in. Compiled out of Release.
struct InteractionDeleteGalleryApp: App {
  var body: some Scene {
    WindowGroup {
      NavigationStack {
        InteractionDetailView(
          interactionId: "i1",
          familyUnitId: "f1",
          interactionsService: FailingDeleteInteractionsService(),
          authManager: OwnerAuthStub()
        )
      }
    }
  }
}

private struct FailingDeleteInteractionsService: InteractionsManaging {
  private struct StubError: Error {}

  private let interaction = Interaction(
    id: "i1", type: .email, direction: .outbound, schoolId: nil, coachId: nil, subject: "Camp follow-up",
    content: "Thanks for the invite.", sentiment: nil, occurredAt: "2026-12-01T10:00:00Z", loggedBy: "owner",
    attachments: nil, familyUnitId: "f1", createdAt: "2026-12-01T10:00:00Z", updatedAt: nil
  )

  func fetchInteraction(id: String) async throws -> Interaction { interaction }
  func fetchLoggedByUserName(userId: String) async throws -> String { "Alex" }
  func deleteInteraction(id: String) async throws { throw StubError() }
  func cascadeDeleteInteraction(id: String) async throws -> CascadeDeleteResult { throw StubError() }

  func fetchInteractions(familyUnitId: String) async throws -> [Interaction] { [interaction] }
  func fetchSchoolContactSignals(familyUnitId: String) async throws -> [SchoolContactSignal] { [] }
  func fetchInteractionsForUser(userId: String) async throws -> [Interaction] { [interaction] }
  func fetchSchools(familyUnitId: String) async throws -> [School] { [] }
  func fetchCoaches(familyUnitId: String) async throws -> [Coach] { [] }
  func createInteraction(_ interaction: InteractionCreateRequest) async throws -> Interaction { throw StubError() }
  func createCoach(_ coach: CoachCreateRequest) async throws -> Coach { throw StubError() }
  func uploadAttachment(interactionId: String, fileName: String, fileData: Data) async throws -> String { throw StubError() }
}

/// Only `user` matters to the detail screen (ownership check); every other member is inert.
@MainActor
private final class OwnerAuthStub: AuthManaging {
  var isAuthenticated = true
  var isCheckingSession = false
  var user: User? = User(
    id: "owner", email: "owner@example.com", emailConfirmedAt: nil, fullName: "Alex", createdAt: "", updatedAt: "",
    role: nil, dateOfBirth: nil
  )
  var session: Session?
  var biometricEnabled = false
  var pendingBiometricEnrollmentOffer = false

  func login(email: String, password: String, captchaToken: String, beforePublish: (() async throws -> Void)?) async throws {}
  func signup(
    email: String, password: String, fullName: String, role: UserRole, familyCode: String?, dateOfBirth: String?,
    graduationYear: Int?, primarySport: String?, gender: String?, zipCode: String?, captchaToken: String,
    skipVerificationEmail: Bool, marketingEmailOptIn: Bool?, beforePublish: (() async throws -> Void)?
  ) async throws {}
  func establishSession(fromTokenHash tokenHash: String) async throws {}
  func logout() async throws {}
  func refreshSession() async throws -> User { user! }
  func currentAccessToken() async -> String? { nil }
  func resendVerificationEmail(email: String, captchaToken: String) async throws {}
  func resetPasswordForEmail(email: String, captchaToken: String) async throws {}
  func updatePassword(newPassword: String) async throws {}
  func updateUser(_ user: User) {}
  func enableBiometrics() throws {}
  func disableBiometrics() {}
  func authenticateWithBiometrics() async throws {}
}
#endif
