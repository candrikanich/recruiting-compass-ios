import LocalAuthentication
import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// The lock is the only place that says how to get back in after a lockout, so its message must never be cut off.
@MainActor
final class BiometricLockViewTests: XCTestCase {
  nonisolated deinit {}

  override func tearDown() {
    clearKeychain()
  }

  func test_everyFailureMessage_isShownInFull() async throws {
    let screens = [
      Screen(name: "iPhone", size: CGSize(width: 390, height: 844)),
      Screen(name: "short, wide iPhone with a side status bar", size: CGSize(width: 466, height: 678), trailingInset: 84),
      Screen(name: "small iPhone", size: CGSize(width: 320, height: 568))
    ]
    for failure in [BiometricError.lockout, .notAvailable, .failed] {
      for screen in screens {
        try await assertMessageShownInFull(failure, on: screen)
      }
    }
  }

  /// Phones without Face ID were told to use it.
  func test_lockNamesTheSensorTheDeviceHas() async throws {
    AccessibilityAutomation.require()
    for (biometry, name) in [(LABiometryType.touchID, "Touch ID"), (.faceID, "Face ID"), (.opticID, "Optic ID")] {
      let message = try XCTUnwrap(BiometricError.failed.message(for: biometry))
      XCTAssertTrue(message.hasPrefix(name), message)
      XCTAssertNotNil(UIImage(systemName: biometry.systemImage), "no icon for \(name)")

      let manager = try await lockedManager(failingWith: .failed)
      let host = UIHostingController(rootView: BiometricLockView(authManager: manager, biometry: biometry))
      let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
      let window = UIWindow(windowScene: scene)
      window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
      window.rootViewController = host
      window.makeKeyAndVisible()
      defer { window.isHidden = true }
      try await Task.sleep(for: .seconds(0.5))
      host.view.layoutIfNeeded()
      XCTAssertNotNil(element(labelled: "Sign in with \(name)", in: host.view), "heading doesn't say \(name)")
      XCTAssertNotNil(element(labelled: message, in: host.view), "message doesn't say \(name)")
    }
  }

  func test_unknownSensor_fallsBackToFaceID() {
    XCTAssertEqual(LABiometryType.none.displayName, "Face ID")
    XCTAssertEqual(LABiometryType.none.systemImage, "faceid")
  }

  // MARK: - Helpers

  private struct Screen {
    let name: String
    let size: CGSize
    var trailingInset: CGFloat = 0
  }

  private func assertMessageShownInFull(_ failure: BiometricError, on screen: Screen) async throws {
    AccessibilityAutomation.require()
    let message = try XCTUnwrap(failure.errorDescription)
    let host = UIHostingController(rootView: BiometricLockView(authManager: try await lockedManager(failingWith: failure)))
    host.additionalSafeAreaInsets.right = screen.trailingInset
    let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
    let window = UIWindow(windowScene: scene)
    window.frame = CGRect(origin: .zero, size: screen.size)
    window.rootViewController = host
    window.makeKeyAndVisible()
    defer { window.isHidden = true }
    // The view's `.task` runs the failing check, then shows the message.
    try await Task.sleep(for: .seconds(0.5))
    host.view.layoutIfNeeded()

    let shown = try XCTUnwrap(
      element(labelled: message, in: host.view), "\(failure) message is missing on \(screen.name)"
    ).accessibilityFrame.size
    let needed = UIHostingController(rootView: Text(message).font(.brand(.callout)).multilineTextAlignment(.center))
      .sizeThatFits(in: CGSize(width: screen.size.width - screen.trailingInset - 80, height: .greatestFiniteMagnitude))
    XCTAssertGreaterThanOrEqual(shown.height, needed.height - 1, "\(failure) message is cut off on \(screen.name): \(shown) of \(needed)")
  }

  private func lockedManager(failingWith failure: BiometricError) async throws -> AuthManager {
    clearKeychain()
    let supabase = MockSupabaseManager()
    let biometrics = MockBiometricService()
    biometrics.authenticateResult = .failure(failure)
    let manager = AuthManager(
      supabaseManager: supabase, biometricService: biometrics, accountProvisioning: MockAccountProvisioning())
    // init() restores in an unstructured Task; let it finish before saving a session.
    while manager.isCheckingSession { await Task.yield() }
    let user = User(
      id: "test-user-id", email: "user@example.com", emailConfirmedAt: nil, fullName: "Sam",
      createdAt: "2024-01-01T00:00:00Z", updatedAt: "2024-01-01T00:00:00Z", role: .player)
    let session = Session(
      accessToken: "token", tokenType: "bearer", expiresIn: 3600,
      expiresAt: Int(Date.now.timeIntervalSince1970) + 3600, refreshToken: "refresh", user: user)
    try KeychainHelper.shared.save(session, forKey: "savedSession")
    supabase.currentSessionResult = session
    try manager.enableBiometrics()
    await manager.restoreSession()
    XCTAssertTrue(manager.isLocked)
    return manager
  }

  private func clearKeychain() {
    for key in ["savedSession", "biometricEnabled"] { try? KeychainHelper.shared.delete(forKey: key) }
  }

  private func element(labelled label: String, in node: NSObject) -> NSObject? {
    if node.accessibilityLabel == label { return node }
    let count = node.accessibilityElementCount()
    var children: [NSObject] = []
    if count != NSNotFound, count > 0 {
      children = (0..<count).compactMap { node.accessibilityElement(at: $0) as? NSObject }
    }
    children += (node as? UIView)?.subviews ?? []
    for child in children {
      if let match = element(labelled: label, in: child) { return match }
    }
    return nil
  }
}
