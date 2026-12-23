import SwiftUI

/// Keeps the shared items on this device with whoever is signed in. Lives here, not in the app view, so a test can run it.
private struct SharedItemsOwnerTracking: ViewModifier {
  let userId: String?
  let isCheckingSession: Bool
  let inbox: SharedItemsInbox
  let deletionRequestedAt: () async throws -> Date?
  let reset: () -> Void

  func body(content: Content) -> some View {
    content
      .onChange(of: userId) { previousId, id in
        UserScopedStateReset.userChanged(from: previousId, to: id, sharedItems: inbox, reset: reset)
        if !isCheckingSession { checkAccountDeletion() }
      }
      // A session that failed to restore never had a user to change from, so new items would keep the last owner.
      .onChange(of: isCheckingSession, initial: true) { _, isChecking in
        guard !isChecking else { return }
        inbox.userChanged(to: userId)
        checkAccountDeletion()
      }
      .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
        inbox.reload()
        checkAccountDeletion()
      }
  }

  private func checkAccountDeletion() {
    Task { await inbox.checkAccountDeletion(requestedAt: deletionRequestedAt) }
  }
}

extension View {
  /// `deletionRequestedAt` asks the server when the signed-in user asked for their account to be deleted, if they did.
  /// `reset` drops the previous user's other state when the account changes.
  func tracksSharedItemsOwner(
    userId: String?, isCheckingSession: Bool, inbox: SharedItemsInbox = .shared,
    deletionRequestedAt: @escaping () async throws -> Date?, reset: @escaping () -> Void
  ) -> some View {
    modifier(SharedItemsOwnerTracking(
      userId: userId, isCheckingSession: isCheckingSession, inbox: inbox, deletionRequestedAt: deletionRequestedAt,
      reset: reset))
  }
}
