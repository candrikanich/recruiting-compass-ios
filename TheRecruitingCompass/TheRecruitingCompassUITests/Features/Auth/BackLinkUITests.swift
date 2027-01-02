import XCTest

/// The Back link on the sign-in and forgot password screens is readable and still a Back button (ios#976).
final class BackLinkUITests: XCTestCase {
  override func setUp() {
    super.setUp()
    continueAfterFailure = false
  }

  @MainActor
  func testSignInAndForgotPassword_backLinksAreReadableButtons() throws {
    let app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launch()

    let signIn = app.buttons["Sign in to your account"]
    XCTAssertTrue(signIn.waitForExistence(timeout: 20))
    signIn.tap()

    let toWelcome = app.buttons["Back to welcome screen"]
    XCTAssertTrue(toWelcome.waitForExistence(timeout: 10))
    try assertReadable(toWelcome)

    app.buttons["Forgot password"].tap()
    let toLogin = app.buttons["Back to login screen"]
    XCTAssertTrue(toLogin.waitForExistence(timeout: 10))
    try assertReadable(toLogin)
  }

  /// Best contrast in the link's own pixels against its first one, which is the header behind it.
  @MainActor
  private func assertReadable(_ element: XCUIElement, line: UInt = #line) throws {
    // Let the push finish, so the pixels are the screen at rest.
    Thread.sleep(forTimeInterval: 1)
    let cgImage = try XCTUnwrap(element.screenshot().image.cgImage)
    var pixels = [UInt8](repeating: 0, count: cgImage.width * cgImage.height * 4)
    let context = try XCTUnwrap(CGContext(
      data: &pixels, width: cgImage.width, height: cgImage.height, bitsPerComponent: 8,
      bytesPerRow: cgImage.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.draw(cgImage, in: CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height))
    let luminances = stride(from: 0, to: pixels.count, by: 4).map { index -> Double in
      let channels = (0..<3).map { offset -> Double in
        let value = Double(pixels[index + offset]) / 255
        return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
      }
      return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
    }
    let background = try XCTUnwrap(luminances.first)
    let best = luminances.map { (max($0, background) + 0.05) / (min($0, background) + 0.05) }.max() ?? 0
    XCTAssertGreaterThanOrEqual(best, 4.5, line: line)
  }
}
