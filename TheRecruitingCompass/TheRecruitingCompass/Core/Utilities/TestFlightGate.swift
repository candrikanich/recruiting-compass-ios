import StoreKit

/// Decides whether this build came from TestFlight, so debug-only affordances never reach App Store users.
enum TestFlightGate {
  /// TestFlight builds report the sandbox App Store environment. Anything else, including an unknown
  /// environment, is treated as not TestFlight.
  static func isTestFlight(environment: AppStore.Environment?) -> Bool {
    environment == .sandbox
  }

  /// Fails closed: a StoreKit error or an unverified transaction means "not TestFlight".
  static func current() async -> Bool {
    #if DEBUG
    // Lets XCUITests reach the TestFlight-only UI; compiled out of Release, so it can't affect shipped builds.
    if ProcessInfo.processInfo.arguments.contains("--uitesting-testflight") { return true }
    #endif
    guard let result = try? await AppTransaction.shared, case .verified(let transaction) = result else {
      return false
    }
    return isTestFlight(environment: transaction.environment)
  }
}
