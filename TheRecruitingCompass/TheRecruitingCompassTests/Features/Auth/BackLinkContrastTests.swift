import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// The Back link sits on the green header of each of these screens and has to be readable there (ios#976).
@MainActor
final class BackLinkContrastTests: XCTestCase {
  nonisolated deinit {}

  /// The best contrast against the first pixel of the header strip, where only the Back link is drawn.
  private func contrast(of screen: some View, headerHeight: CGFloat, style: UIUserInterfaceStyle) async throws -> Double {
    let window = try hostScreen(NavigationStack { screen })
    window.overrideUserInterfaceStyle = style
    defer { window.isHidden = true }
    await settleScreen()
    let strip = CGRect(x: 0, y: window.safeAreaInsets.top, width: 200, height: headerHeight)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 2
    format.preferredRange = .standard
    let image = UIGraphicsImageRenderer(bounds: strip, format: format).image { _ in
      window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
    }
    let cgImage = try XCTUnwrap(image.cgImage)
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
    return luminances.map { (max($0, background) + 0.05) / (min($0, background) + 0.05) }.max() ?? 0
  }

  private func assertReadable(_ screen: some View, headerHeight: CGFloat, line: UInt = #line) async throws {
    for style in [UIUserInterfaceStyle.light, .dark] {
      let measured = try await contrast(of: screen, headerHeight: headerHeight, style: style)
      XCTAssertGreaterThanOrEqual(measured, 4.5, "style \(style.rawValue): \(measured)", line: line)
    }
  }

  func testLogin() async throws {
    try await assertReadable(LoginView(), headerHeight: 52)
  }

  func testForgotPassword() async throws {
    try await assertReadable(ForgotPasswordView(), headerHeight: 52)
  }

  func testResetPassword() async throws {
    try await assertReadable(ResetPasswordView(), headerHeight: 76)
  }

  func testEmailVerification() async throws {
    try await assertReadable(EmailVerificationView(authManager: MockAuthManager()), headerHeight: 76)
  }
}
