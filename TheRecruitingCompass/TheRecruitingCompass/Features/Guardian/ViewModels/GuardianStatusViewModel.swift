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

  private let guardianService: any GuardianManaging
  private let authManager: any AuthManaging

  var isPending: Bool { status?.locked == true }

  init(
    guardianService: (any GuardianManaging)? = nil,
    authManager: (any AuthManaging)? = nil
  ) {
    self.guardianService = guardianService ?? GuardianServiceImpl()
    self.authManager = authManager ?? AuthManager.shared
  }

  func refresh() async {
    guard let token = authManager.session?.accessToken else {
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
    guard let token = authManager.session?.accessToken else { return }
    isResending = true
    defer { isResending = false }
    do {
      try await guardianService.resend(accessToken: token, guardianEmail: nil)
      resendMessage = "Confirmation email resent."
    } catch {
      resendMessage = (error as? GuardianServiceError)?.message(fallback: Self.resendFailed)
        ?? Self.resendFailed
    }
  }
}
