import SwiftUI
import UIKit
import XCTest
@testable import TheRecruitingCompass

/// What a guardian sees when the claim link opens (ios#456): the sheet starts on create-account, because only that
/// path signs up with `skipVerificationEmail: true` and so joins the player's family.
@MainActor
final class GuardianClaimViewTests: XCTestCase {
  nonisolated deinit {}

  private let details = GuardianClaimDetails(
    guardianEmail: "guardian@example.com", playerName: "Alex Player",
    playerDateOfBirth: "2011-01-01", playerGraduationYear: 2029, expiresAt: "2026-12-31T00:00:00Z")

  private func makeViewModel(creatingAccount: Bool) -> GuardianClaimViewModel {
    let service = MockGuardianService()
    service.mockClaimDetails = details
    let viewModel = GuardianClaimViewModel(
      token: "t", guardianService: service, authManager: MockAuthManager(),
      turnstileTokenProvider: MockTurnstileTokenProvider())
    viewModel.state = .loaded(details)
    if !creatingAccount { viewModel.isCreatingAccount = false }
    return viewModel
  }

  func testSheetOpensOnTheCreateAccountForm() {
    let texts = renderedTexts(of: GuardianClaimView(viewModel: makeViewModel(creatingAccount: true)))

    for expected in ["First name", "Last name", "Confirm password", "Create account & confirm"] {
      XCTAssertTrue(texts.contains(expected), "Missing \(expected), got \(texts)")
    }
    XCTAssertFalse(texts.contains("Sign in & confirm"), "Sign-in form must not be the default, got \(texts)")
  }

  func testSignInFormShowsWhenGuardianSwitchesToIt() {
    let texts = renderedTexts(of: GuardianClaimView(viewModel: makeViewModel(creatingAccount: false)))

    XCTAssertTrue(texts.contains("Sign in & confirm"), "Got \(texts)")
    XCTAssertFalse(texts.contains("Create account & confirm"), "Got \(texts)")
    XCTAssertFalse(texts.contains("First name"), "Got \(texts)")
  }

  // MARK: - Consent block (ios#878)

  private static let statement = "I am Alex Player's parent or legal guardian. I consent to their use of "
    + "The Recruiting Compass, and I agree to the Terms and Privacy Policy for myself and on their behalf."
  private static let consentTexts = [
    "What you're agreeing to", "Once you confirm, Alex Player can:", "message college coaches",
    "publish a recruiting profile that anyone with the link can view", "Read the", "Terms", "Privacy Policy",
    statement
  ]
  private static let oldLabel = "I agree to the Terms of Service and Privacy Policy"

  private func signedInViewModel(email: String = "guardian@example.com") -> GuardianClaimViewModel {
    let auth = MockAuthManager()
    auth.isAuthenticated = true
    auth.user = User(
      id: "g1", email: email, emailConfirmedAt: nil, fullName: "Guardian",
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .parent, dateOfBirth: nil)
    let service = MockGuardianService()
    service.mockClaimDetails = details
    let viewModel = GuardianClaimViewModel(
      token: "t", guardianService: service, authManager: auth,
      turnstileTokenProvider: MockTurnstileTokenProvider(), announcer: MockAccessibilityAnnouncer())
    viewModel.state = .loaded(details)
    return viewModel
  }

  private func assertShowsConsentBlock(
    _ viewModel: GuardianClaimViewModel, _ path: String, file: StaticString = #filePath, line: UInt = #line
  ) {
    let texts = renderedTexts(of: GuardianClaimView(viewModel: viewModel))
    for expected in Self.consentTexts {
      XCTAssertTrue(texts.contains(expected), "\(path) is missing \(expected), got \(texts)", file: file, line: line)
    }
    XCTAssertFalse(texts.contains(Self.oldLabel), "\(path) still shows the old checkbox", file: file, line: line)
  }

  func testConsentBlockShowsWhenAlreadySignedIn() {
    assertShowsConsentBlock(signedInViewModel(), "Signed in")
  }

  func testConsentBlockShowsOnTheSignInForm() {
    assertShowsConsentBlock(makeViewModel(creatingAccount: false), "Sign in")
  }

  func testConsentBlockShowsOnTheCreateAccountForm() {
    assertShowsConsentBlock(makeViewModel(creatingAccount: true), "Create account")
  }

  func testNoConsentBlockForTheWrongAccount() {
    let texts = renderedTexts(of: GuardianClaimView(viewModel: signedInViewModel(email: "other@example.com")))

    XCTAssertFalse(texts.contains(Self.statement), "Got \(texts)")
  }

  func testNoConsentBlockForAnUnusableLink() {
    let service = MockGuardianService()
    service.shouldThrowResolveClaimError = true
    let viewModel = GuardianClaimViewModel(
      token: "t", guardianService: service, authManager: MockAuthManager(),
      turnstileTokenProvider: MockTurnstileTokenProvider())

    let texts = renderedTexts(of: GuardianClaimView(viewModel: viewModel))

    XCTAssertFalse(texts.contains("What you're agreeing to"), "Got \(texts)")
  }

  func testMissingConsentErrorIsShown() async {
    let viewModel = signedInViewModel()
    await viewModel.confirm()

    let error = "Please tick the box to confirm Alex Player's account."
    let texts = await renderedTexts(of: GuardianClaimView(viewModel: viewModel), waitingFor: error)

    XCTAssertTrue(texts.contains(error), "Got \(texts)")
  }

  /// The accessibility value alone can't show that sighted guardians see the tick.
  func testTickedBoxIsDrawnFilled() throws {
    let unticked = try drawnArea(of: .accentPrimary, isAccepted: false)
    let ticked = try drawnArea(of: .accentPrimary, isAccepted: true)

    // An outlined 20pt box covers far less than half of its area; a filled one covers most of it.
    XCTAssertGreaterThan(ticked - unticked, 200, "Ticked \(ticked), unticked \(unticked)")
  }

  /// A gray tick on an unticked box, filled or outlined, would read as consent already given. The outlined tick adds
  /// only about 14 square points, and runtimes draw the box differently, so compare with a real empty box.
  func testUntickedBoxIsDrawnEmpty() throws {
    let unticked = try drawnArea(of: .iconGray, isAccepted: false)
    let ticked = try drawnArea(of: .iconGray, isAccepted: true)
    let emptyBox = try drawnArea(of: .iconGray, in: Image(systemName: "square")
      .font(.system(size: 20))
      .foregroundStyle(Color.iconGray))

    XCTAssertGreaterThan(emptyBox, 20, "The reference box should be drawn")
    XCTAssertEqual(unticked - ticked, emptyBox, accuracy: 5, "Unticked \(unticked), ticked \(ticked)")
  }

  func testSignupCheckboxWordingIsUnchanged() {
    let texts = renderedTexts(of: TermsCheckbox(
      isChecked: .constant(false), onTermsPressed: {}, onPrivacyPressed: {}))

    XCTAssertTrue(texts.contains(Self.oldLabel), "Got \(texts)")
  }

  // MARK: - Helpers

  /// Square points of the consent block drawn in `color`.
  private func drawnArea(of color: Color, isAccepted: Bool) throws -> Double {
    try drawnArea(
      of: color,
      in: GuardianConsentView(athleteName: "Alex", isAccepted: .constant(isAccepted), error: nil).frame(width: 350))
  }

  /// Square points of `view` drawn in `color`.
  private func drawnArea(of color: Color, in view: some View) throws -> Double {
    let scale = 2
    let renderer = ImageRenderer(content: view.background(Color.white).environment(\.colorScheme, .light))
    renderer.scale = CGFloat(scale)
    let image = try XCTUnwrap(renderer.cgImage)
    let wanted = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
    var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
    XCTAssertTrue(wanted.getRed(&red, green: &green, blue: &blue, alpha: nil))
    let expected = [red, green, blue].map { Int(($0 * 255).rounded()) }

    var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
    let context = try XCTUnwrap(CGContext(
      data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
      space: XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let matching = stride(from: 0, to: pixels.count, by: 4).filter { offset in
      (0..<3).allSatisfy { abs(Int(pixels[offset + $0]) - expected[$0]) <= 6 }
    }
    return Double(matching.count) / Double(scale * scale)
  }

  private func renderedTexts(of view: some View) -> [String] {
    let window = shownWindow(for: view)
    defer { window.isHidden = true }
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    return texts(in: window)
  }

  /// For async tests: running the run loop there would keep the view's own `.task` from finishing its load.
  private func renderedTexts(of view: some View, waitingFor expected: String) async -> [String] {
    let window = shownWindow(for: view)
    defer { window.isHidden = true }
    let deadline = ContinuousClock.now + .seconds(10)
    var found = texts(in: window)
    while !found.contains(expected), ContinuousClock.now < deadline {
      try? await Task.sleep(for: .milliseconds(50))
      found = texts(in: window)
    }
    return found
  }

  private func shownWindow(for view: some View) -> UIWindow {
    AccessibilityAutomation.require()
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 2400))
    window.rootViewController = UIHostingController(rootView: view)
    window.makeKeyAndVisible()
    window.rootViewController?.view.layoutIfNeeded()
    return window
  }

  private func texts(in window: UIWindow) -> [String] {
    var texts: [String] = []
    if let root = window.rootViewController?.view { collect(root, into: &texts) }
    return texts
  }

  private func collect(_ node: Any, into texts: inout [String]) {
    guard let object = node as? NSObject else { return }
    if let label = object.accessibilityLabel, !label.isEmpty { texts.append(label) }
    let count = object.accessibilityElementCount()
    if count != NSNotFound, count > 0 {
      for index in 0..<count {
        if let child = object.accessibilityElement(at: index) { collect(child, into: &texts) }
      }
    }
    object.accessibilityElements?.forEach { collect($0, into: &texts) }
    (object as? UIView)?.subviews.forEach { collect($0, into: &texts) }
  }
}
