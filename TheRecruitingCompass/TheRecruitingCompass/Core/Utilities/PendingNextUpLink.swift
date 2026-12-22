import Foundation

/// A widget tap waiting for the dashboard. On a cold start it arrives before the session is restored.
struct PendingNextUpLink: Equatable {
  private(set) var destination: NextUpDestination?

  /// A signed-out tap only opens the app: held any longer, it would act on whoever signs in next.
  mutating func receive(_ destination: NextUpDestination, isCheckingSession: Bool, isAuthenticated: Bool) {
    self.destination = isCheckingSession || isAuthenticated ? destination : nil
  }

  mutating func sessionCheckEnded(isAuthenticated: Bool) {
    if !isAuthenticated { destination = nil }
  }

  mutating func clear() {
    destination = nil
  }

  /// Hidden while locked: a sheet would open on top of the Face ID screen.
  func ready(isLocked: Bool) -> NextUpDestination? {
    isLocked ? nil : destination
  }
}
