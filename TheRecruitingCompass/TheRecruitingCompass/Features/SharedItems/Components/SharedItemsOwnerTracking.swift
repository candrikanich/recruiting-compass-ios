import SwiftUI

/// Keeps the shared items on this device with whoever is signed in. Lives here, not in the app view, so a test can run it.
private struct SharedItemsOwnerTracking: ViewModifier {
  let userId: String?
  let isCheckingSession: Bool
  let inbox: SharedItemsInbox
  let reset: () -> Void

  func body(content: Content) -> some View {
    content
      .onChange(of: userId) { previousId, id in
        UserScopedStateReset.userChanged(from: previousId, to: id, sharedItems: inbox, reset: reset)
      }
      // A session that failed to restore never had a user to change from, so new items would keep the last owner.
      .onChange(of: isCheckingSession, initial: true) { _, isChecking in
        if !isChecking { inbox.userChanged(to: userId) }
      }
      .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
        inbox.reload()
      }
  }
}

extension View {
  /// `reset` drops the previous user's other state when the account changes.
  func tracksSharedItemsOwner(
    userId: String?, isCheckingSession: Bool, inbox: SharedItemsInbox = .shared, reset: @escaping () -> Void
  ) -> some View {
    modifier(SharedItemsOwnerTracking(userId: userId, isCheckingSession: isCheckingSession, inbox: inbox, reset: reset))
  }
}
