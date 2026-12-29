import Foundation
import Observation
import OSLog

private let logger = Logger(
  subsystem: "com.chrisandrikanich.TheRecruitingCompass",
  category: "AnalyticsSharingViewModel"
)

/// Drives the "Share usage analytics" toggle. The setting lives on the account, so it is read from the
/// signed-in `User` (decoded from the users row) and written back through the same row.
@Observable
@MainActor
final class AnalyticsSharingViewModel {

  nonisolated deinit {}

  /// Footer under the toggle; lives here so a test can pin the wording.
  static let footer = String(
    localized: """
    Share which features you use, plus your role and graduation year, so we can improve \
    The Recruiting Compass. It's never used for advertising. It's off for athletes under 18 \
    unless they turn it on. We still receive error reports either way, so we can fix problems.
    """
  )

  private(set) var isSharing: Bool
  private(set) var isSaving = false
  var errorMessage: String?

  private let authManager: any AuthManaging
  private let service: any AnalyticsConsentManaging

  init(authManager: any AuthManaging, service: any AnalyticsConsentManaging = AnalyticsConsentService()) {
    self.authManager = authManager
    self.service = service
    self.isSharing = authManager.user?.sharesAnalytics ?? true
  }

  /// Local analytics only change after the server accepted the write, so the toggle never claims a
  /// choice the account doesn't hold; a failed save puts the switch back.
  func setSharing(_ newValue: Bool) async {
    guard let user = authManager.user, newValue != isSharing, !isSaving else { return }
    let previous = isSharing
    isSharing = newValue
    isSaving = true
    errorMessage = nil
    defer { isSaving = false }

    do {
      try await service.setOptOut(!newValue, userId: user.id)
      apply(optOut: !newValue, savedFor: user.id)
    } catch {
      logger.error("Analytics setting update failed: \(error.localizedDescription)")
      isSharing = previous
      errorMessage = String(
        localized: "Couldn't update your analytics setting. Check your connection and try again."
      )
    }
  }

  /// The save can answer after the account changed. It then touches no account, but with nobody signed in
  /// an opt-out still quiets this device.
  private func apply(optOut: Bool, savedFor userId: String) {
    if let current = authManager.user {
      guard current.id == userId else { return }
      authManager.updateUser(current.withAnalyticsOptOut(optOut))
    } else if !optOut {
      return
    }
    Analytics.applyConsent(optOut: optOut)
  }
}
