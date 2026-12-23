import Observation

/// A widget tap waiting for the dashboard. On a cold start it arrives before the session is restored.
///
/// Observable, not a struct in `@State`: the dashboard reads it through a computed binding, which hands back the
/// value from the app's last update and so missed a link that arrived since.
@MainActor
@Observable
final class PendingNextUpLink {
  private(set) var destination: NextUpDestination?

  nonisolated deinit {}

  /// A signed-out tap only opens the app: held any longer, it would act on whoever signs in next.
  func receive(_ destination: NextUpDestination, isCheckingSession: Bool, isAuthenticated: Bool) {
    self.destination = isCheckingSession || isAuthenticated ? destination : nil
  }

  func sessionCheckEnded(isAuthenticated: Bool) {
    if !isAuthenticated { destination = nil }
  }

  func clear() {
    destination = nil
  }

  /// Hidden while locked: a sheet would open on top of the Face ID screen.
  func ready(isLocked: Bool) -> NextUpDestination? {
    isLocked ? nil : destination
  }
}
