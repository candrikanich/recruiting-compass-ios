/// What fills the window. The lock replaces the app instead of covering it: sheets open above an overlay.
enum RootRoute: Equatable {
  case updateRequired
  case checkingSession
  case locked
  case signedIn
  case signedOut

  static func route(
    isUpdateRequired: Bool, isCheckingSession: Bool, isLocked: Bool, isAuthenticated: Bool
  ) -> RootRoute {
    if isUpdateRequired { return .updateRequired }
    if isCheckingSession { return .checkingSession }
    guard isAuthenticated else { return .signedOut }
    return isLocked ? .locked : .signedIn
  }
}
