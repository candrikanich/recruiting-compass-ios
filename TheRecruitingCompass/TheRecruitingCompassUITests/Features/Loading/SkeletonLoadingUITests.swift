import XCTest

/// What VoiceOver can reach on a list screen's loading state, and screenshots of it.
///
/// The list screens only reach loading with a live backend, so these launch the Debug-only skeleton gallery
/// (`--skeleton-gallery "<label>"`): the same `LoadableContent` + `SkeletonListView` the screens render, no network.
/// XCUITest's own hierarchy lists views VoiceOver skips, so the gallery also takes `--voiceover-probe`, which prints
/// the elements a VoiceOver traversal would visit (see `VoiceOverProbe`). Screenshots go to the xcresult and to
/// `/tmp/trc-707-shots`; they show placeholders only, no user data.
final class SkeletonLoadingUITests: XCTestCase {
  private static let screens = [
    (title: "Coaches", label: "Loading coaches"),
    (title: "Tasks", label: "Loading tasks"),
    (title: "Events", label: "Loading events")
  ]

  override func tearDown() {
    XCUIDevice.shared.appearance = .light
    super.tearDown()
  }

  private func launchGallery(label: String, dark: Bool = false, probe: Bool = false) -> XCUIApplication {
    let app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launchArguments.append(contentsOf: ["--skeleton-gallery", label])
    if probe { app.launchArguments.append("--voiceover-probe") }
    XCUIDevice.shared.appearance = dark ? .dark : .light
    app.launch()
    return app
  }

  @MainActor
  func test_loadingState_isOneFocusableElement_andNoPlaceholderRowIsReachable() {
    for screen in Self.screens {
      let app = launchGallery(label: screen.label, probe: true)
      let report = app.staticTexts["voiceover-probe-report"]
      let filled = NSPredicate(format: "label != ''")
      let reported = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: filled, object: report)], timeout: 15)
      XCTAssertEqual(reported, .completed, "\(screen.label): the probe never reported")

      let focusable = report.label.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
      XCTAssertEqual(
        focusable.filter { $0 != screen.title }, [screen.label],
        "\(screen.label): VoiceOver should reach one 'Loading' element besides the nav title; got \(focusable)"
      )
      XCTAssertFalse(focusable.contains { $0.localizedCaseInsensitiveContains("placeholder") },
                     "\(screen.label): redacted placeholder text is reachable by VoiceOver")
      app.terminate()
    }
  }

  @MainActor
  func test_loadingState_screenshots_lightAndDark() {
    continueAfterFailure = true
    for screen in Self.screens {
      for dark in [false, true] {
        let app = launchGallery(label: screen.label, dark: dark)
        XCTAssertTrue(app.staticTexts[screen.title].waitForExistence(timeout: 15),
                      "\(screen.label): gallery did not appear")
        sleep(1)
        let screenshot = app.screenshot()
        let name = "\(screen.label.replacingOccurrences(of: " ", with: "-").lowercased())-\(dark ? "dark" : "light")"
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        let directory = URL(fileURLWithPath: "/tmp/trc-707-shots")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? screenshot.pngRepresentation.write(to: directory.appendingPathComponent("\(name).png"))
        app.terminate()
      }
    }
  }
}
