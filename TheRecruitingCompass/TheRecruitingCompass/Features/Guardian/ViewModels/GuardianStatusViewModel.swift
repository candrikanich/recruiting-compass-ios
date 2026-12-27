import Foundation
import Observation
import OSLog

private let logger = Logger(
  subsystem: "com.chrisandrikanich.TheRecruitingCompass",
  category: "GuardianStatusViewModel"
)

/// Drives the dashboard's guardian-pending banner. Fails open on any network
/// error — a status-check failure must never fabricate a lock.
@Observable
@MainActor
final class GuardianStatusViewModel {
  nonisolated deinit {}

  var status: GuardianStatus?
  var isLoading = false
  /// True once a lookup has finished, whether it succeeded or failed. Lets the verify-email banner wait for the
  /// answer instead of flashing before the guardian banner.
  private(set) var hasLoaded = false
  var isResending = false
  var resendMessage: String?
  private(set) var resendMessageIsError = false

  private let guardianService: any GuardianManaging
  private let authManager: any AuthManaging

  var emailInput = ""
  var isChangingEmail = false

  var isPending: Bool { status?.locked == true }

  /// No live claim to resend (never invited, expired or revoked): the player must name a guardian. Mirrors web's
  /// `hasNoGuardianYet`.
  var needsGuardianInvite: Bool {
    ["none", "expired", "revoked"].contains(status?.status)
  }

  var canSendEnteredEmail: Bool {
    !isResending && !emailInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  init(
    guardianService: (any GuardianManaging)? = nil,
    authManager: (any AuthManaging)? = nil
  ) {
    self.guardianService = guardianService ?? GuardianServiceImpl()
    self.authManager = authManager ?? AuthManager.shared
  }

  func refresh() async {
    guard let token = await authManager.currentAccessToken() else {
      hasLoaded = true
      return
    }
    isLoading = true
    defer { isLoading = false }
    do {
      status = try await guardianService.fetchStatus(accessToken: token)
      hasLoaded = true
    } catch {
      // A cancelled lookup (e.g. a tab switch mid-flight) is not an answer; `.task` re-runs on return.
      if Task.isCancelled || (error as? URLError)?.code == .cancelled { return }
      logger.error("Failed to fetch guardian status: \(error.localizedDescription)")
      hasLoaded = true
    }
  }

  private static let resendFailed = "Couldn't resend the confirmation email. Check your connection and try again."

  func resend() async {
    guard !isResending else { return }
    isResending = true
    defer { isResending = false }
    guard let token = await authManager.currentAccessToken() else { return }
    do {
      try await guardianService.resend(accessToken: token, guardianEmail: nil)
      resendMessage = "Confirmation email resent."
      resendMessageIsError = false
    } catch {
      resendMessageIsError = true
      resendMessage = (error as? GuardianServiceError)?.message(fallback: Self.resendFailed)
        ?? Self.resendFailed
    }
  }

  private static let sendFailed = "Couldn't send that email. Check the address and try again."

  func beginChangingEmail() { isChangingEmail = true }

  func cancelChangingEmail() {
    isChangingEmail = false
    emailInput = ""
  }

  /// Invites a guardian (status none/expired/revoked) or swaps the address on a pending claim. The server
  /// validates the address and rate-limits; its message is shown as sent.
  func sendToEnteredEmail() async {
    let email = emailInput.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !isResending, !email.isEmpty else { return }
    let wasUninvited = needsGuardianInvite
    isResending = true
    defer { isResending = false }
    guard let token = await authManager.currentAccessToken() else { return }
    do {
      try await guardianService.resend(accessToken: token, guardianEmail: email)
      resendMessage = wasUninvited ? "Invite sent." : "Sent to the new address."
      resendMessageIsError = false
      cancelChangingEmail()
      await refresh()
    } catch {
      resendMessageIsError = true
      resendMessage = (error as? GuardianServiceError)?.message(fallback: Self.sendFailed) ?? Self.sendFailed
    }
  }
}
