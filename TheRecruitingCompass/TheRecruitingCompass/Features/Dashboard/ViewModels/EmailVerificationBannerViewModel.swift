import Foundation
import Observation
import OSLog

private let logger = Logger(
  subsystem: "com.chrisandrikanich.TheRecruitingCompass",
  category: "EmailVerificationBannerViewModel"
)

/// Drives the dashboard's email-verification banner. Mirrors
/// `GuardianStatusViewModel` — fails open on any network error, never blocks
/// the dashboard on a status-check or resend failure.
@Observable
@MainActor
final class EmailVerificationBannerViewModel {
  nonisolated deinit {}

  var isResending = false
  var resendMessage: String?
  var resendFailed = false
  /// Owned here (not view-local @State) so it survives DashboardView being
  /// recreated — e.g. iPad's NavigationSplitView rebuilds the detail branch
  /// on every destination switch, which would otherwise reset a view-local
  /// dismiss flag on every trip back to the dashboard.
  var isDismissed = false

  private let emailVerificationService: any EmailVerificationManaging
  private let authManager: any AuthManaging

  var isVerified: Bool { authManager.user?.emailConfirmedAt != nil }

  /// `guardian` is the athlete's guardian lookup, or nil for members who have none (never held back).
  func isVisible(guardian: GuardianStatusViewModel?, confirmationAsksToVerify: Bool = false) -> Bool {
    EmailVerificationBannerVisibility.isVisible(
      isVerified: isVerified,
      isDismissed: isDismissed,
      guardian: guardian.map { (loaded: $0.hasLoaded, locked: $0.isPending) },
      confirmationAsksToVerify: confirmationAsksToVerify
    )
  }

  init(
    emailVerificationService: (any EmailVerificationManaging)? = nil,
    authManager: (any AuthManaging)? = nil
  ) {
    self.emailVerificationService = emailVerificationService ?? EmailVerificationServiceImpl()
    self.authManager = authManager ?? AuthManager.shared
  }

  /// Re-fetches the user profile so a verification completed since last
  /// launch (e.g. the user tapped the emailed link) is picked up. Mirrors
  /// web's `onMounted() => userStore.refreshVerificationStatus()`.
  func refresh() async {
    guard !isVerified else { return }
    do {
      _ = try await authManager.refreshSession()
    } catch {
      logger.error("Failed to refresh session for verification status: \(error.localizedDescription)")
    }
  }

  func resend() async {
    let account = authManager.user?.id
    isResending = true
    defer { isResending = false }
    guard let token = await authManager.currentAccessToken() else {
      guard authManager.user?.id == account else { return }
      resendMessage = "Please sign in again to resend."
      resendFailed = true
      return
    }
    do {
      try await emailVerificationService.resend(accessToken: token)
      resendMessage = "Sent!"
      resendFailed = false
    } catch EmailVerificationServiceError.server(401, message: _) {
      // Dashboard may have stayed mounted past the token's expiry — refresh
      // once and retry, same as DashboardViewModel.fetchSuggestions().
      await retryAfterRefresh(startedBy: account)
    } catch {
      resendMessage = (error as? EmailVerificationServiceError)?.errorDescription ?? "Could not resend. Please try again."
      resendFailed = true
    }
  }

  private func retryAfterRefresh(startedBy account: String?) async {
    do {
      _ = try await authManager.refreshSession()
      // The token below belongs to whoever is signed in now.
      guard authManager.user?.id == account else { return }
      guard let token = await authManager.currentAccessToken() else {
        guard authManager.user?.id == account else { return }
        resendMessage = "Please sign in again to resend."
        resendFailed = true
        return
      }
      try await emailVerificationService.resend(accessToken: token)
      resendMessage = "Sent!"
      resendFailed = false
    } catch {
      guard authManager.user?.id == account else { return }
      logger.warning("Resend failed after session refresh: \(error.localizedDescription)")
      resendMessage = "Could not resend. Please try again."
      resendFailed = true
    }
  }
}
