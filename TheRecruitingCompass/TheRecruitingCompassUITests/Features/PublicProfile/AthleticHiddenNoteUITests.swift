import UIKit
import XCTest

/// The "athletic details hidden" note on the public profile editor (web#2172 parity).
///
/// Launches the Debug-only `--athletic-note-gallery`: the real note over a real `PublicProfileViewModel` and a stub
/// service, so no backend or sign-in is needed. Copy is asserted verbatim against web.
final class AthleticHiddenNoteUITests: XCTestCase {
  private static let webCopy =
    "Athletic details and social links are now hidden by default on public profiles for athletes under 18, " +
    "and this has been applied to this profile. To show them again, turn on “Athletic details and social " +
    "links” under Section Configuration."

  override func tearDown() {
    XCUIDevice.shared.appearance = .light
    super.tearDown()
  }

  private func launch(dismissFails: Bool = false, slow: Bool = false, dark: Bool = false, readOnly: Bool = false) -> XCUIApplication {
    let app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launchArguments.append("--athletic-note-gallery")
    if slow { app.launchArguments.append("--athletic-note-dismiss-slow") }
    if readOnly { app.launchArguments.append("--athletic-note-read-only") }
    if dismissFails { app.launchArguments.append("--athletic-note-dismiss-fails") }
    XCUIDevice.shared.appearance = dark ? .dark : .light
    app.launch()
    return app
  }

  private func attachScreenshot(_ app: XCUIApplication, named name: String) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  @MainActor
  func testNoteShowsTheWebCopyAndDismissRemovesIt() {
    let app = launch()
    let note = app.staticTexts["athletic-hidden-notice-text"]
    XCTAssertTrue(note.waitForExistence(timeout: 15), "The note should show for a hidden minor profile")
    XCTAssertEqual(note.label, Self.webCopy)
    attachScreenshot(app, named: "athletic-note-light")

    let dismiss = app.buttons["Dismiss note"]
    XCTAssertTrue(dismiss.exists)
    XCTAssertGreaterThanOrEqual(dismiss.frame.height, 44)
    XCTAssertGreaterThanOrEqual(dismiss.frame.width, 44)
    dismiss.tap()
    XCTAssertTrue(note.waitForNonExistence(timeout: 5), "A successful dismiss removes the note")
  }

  @MainActor
  func testDismissButtonIsDisabledWhileTheRequestIsInFlight() {
    let app = launch(slow: true)
    let note = app.staticTexts["athletic-hidden-notice-text"]
    XCTAssertTrue(note.waitForExistence(timeout: 15))
    let dismiss = app.buttons["Dismiss note"]
    dismiss.tap()
    let disabled = NSPredicate(format: "isEnabled == false")
    XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: disabled, object: dismiss)], timeout: 3), .completed)
    XCTAssertTrue(note.waitForNonExistence(timeout: 10))
  }

  @MainActor
  func testFailedDismissKeepsTheNoteAndShowsTheError() {
    let app = launch(dismissFails: true)
    let note = app.staticTexts["athletic-hidden-notice-text"]
    XCTAssertTrue(note.waitForExistence(timeout: 15))
    app.buttons["Dismiss note"].tap()
    XCTAssertTrue(app.staticTexts["Couldn't dismiss this. Try again."].waitForExistence(timeout: 5))
    XCTAssertTrue(note.exists, "A failed dismiss must not look successful")
  }

  @MainActor
  func testReadOnlyFamilyKeepsTheNoteAndItsDismissIsDimmedAndInert() {
    let app = launch(readOnly: true)
    let note = app.staticTexts["athletic-hidden-notice-text"]
    XCTAssertTrue(note.waitForExistence(timeout: 15), "The note stays visible while read-only")
    let dismiss = app.buttons["Dismiss note"]
    XCTAssertTrue(dismiss.exists, "VoiceOver keeps the control's label")
    XCTAssertFalse(dismiss.isEnabled, "The dismiss control is dimmed while read-only")
    dismiss.tap()
    XCTAssertTrue(note.exists, "Tapping the dimmed control must not dismiss")
    XCTAssertFalse(app.staticTexts["athletic-hidden-notice-error"].exists, "No error is shown")
  }

  @MainActor
  func testWritableFamilyDismissButtonIsEnabled() {
    let app = launch()
    XCTAssertTrue(app.staticTexts["athletic-hidden-notice-text"].waitForExistence(timeout: 15))
    XCTAssertTrue(app.buttons["Dismiss note"].isEnabled)
  }

  @MainActor
  func testNoteInDarkMode() {
    let app = launch(dark: true)
    XCTAssertTrue(app.staticTexts["athletic-hidden-notice-text"].waitForExistence(timeout: 15))
    attachScreenshot(app, named: "athletic-note-dark")
  }

  @MainActor
  func testFailedDismissShowsTheErrorInDarkMode() throws {
    let app = launch(dismissFails: true, dark: true)
    XCTAssertTrue(app.staticTexts["athletic-hidden-notice-text"].waitForExistence(timeout: 15))
    app.buttons["Dismiss note"].tap()
    let error = app.staticTexts["athletic-hidden-notice-error"]
    XCTAssertTrue(error.waitForExistence(timeout: 5))
    XCTAssertEqual(error.label, "Couldn't dismiss this. Try again.")
    attachScreenshot(app, named: "athletic-note-error-dark")

    // Measures the rendered text, not the colour constant: the card is the element's most common pixel, and the
    // glyph is the pixel that contrasts most with it (antialiased edges only ever blend toward the card).
    let pixels = SRGBPixel.all(in: error.screenshot().image)
    let counts = Dictionary(pixels.map { ($0, 1) }, uniquingKeysWith: +)
    let card = try XCTUnwrap(counts.max { $0.value < $1.value }?.key)
    let glyph = try XCTUnwrap(pixels.max { $0.contrast(with: card) < $1.contrast(with: card) })
    XCTAssertLessThan(card.luminance, 0.05, "Expected the dark card behind the error, got \(card)")
    XCTAssertTrue(glyph.red > glyph.green && glyph.red > glyph.blue, "Expected red error text, got \(glyph)")
    XCTAssertGreaterThanOrEqual(glyph.contrast(with: card), 4.5,
                                "Rendered error text \(glyph) on card \(card) must meet WCAG AA (4.5:1) in dark mode")
  }
}

/// One opaque pixel of an XCUITest screenshot, redrawn into sRGB so WCAG luminance applies.
private struct SRGBPixel: Hashable, CustomStringConvertible {
  let red: UInt8
  let green: UInt8
  let blue: UInt8

  static func all(in image: UIImage) -> [SRGBPixel] {
    guard let cgImage = image.cgImage, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return [] }
    let width = cgImage.width
    let height = cgImage.height
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    bytes.withUnsafeMutableBytes { buffer in
      let context = CGContext(
        data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
      )
      context?.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
    }
    return stride(from: 0, to: bytes.count, by: 4).map {
      SRGBPixel(red: bytes[$0], green: bytes[$0 + 1], blue: bytes[$0 + 2])
    }
  }

  var luminance: Double {
    func linear(_ channel: UInt8) -> Double {
      let value = Double(channel) / 255
      return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
  }

  func contrast(with other: SRGBPixel) -> Double {
    let (lighter, darker) = (max(luminance, other.luminance), min(luminance, other.luminance))
    return (lighter + 0.05) / (darker + 0.05)
  }

  var description: String { String(format: "#%02x%02x%02x", red, green, blue) }
}
