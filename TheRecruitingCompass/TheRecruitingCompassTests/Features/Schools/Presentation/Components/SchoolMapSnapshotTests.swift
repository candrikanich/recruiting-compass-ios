import SwiftUI
import UIKit
import XCTest
@testable import TheRecruitingCompass

@MainActor
final class SchoolMapSnapshotTests: XCTestCase {
  nonisolated deinit {}

  private func key(scheme: ColorScheme = .light, id: String = "s1", lat: Double = 36.13, width: CGFloat = 340) -> SchoolMapSnapshotKey {
    SchoolMapSnapshotKey(schoolId: id, latitude: lat, longitude: -80.27, colorScheme: scheme, width: width)
  }

  private func image() -> UIImage {
    UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { _ in }
  }

  private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func increment() { lock.lock(); value += 1; lock.unlock() }
    var count: Int { lock.lock(); defer { lock.unlock() }; return value }
  }

  func testKey_differsByColorScheme() {
    XCTAssertNotEqual(key(scheme: .light), key(scheme: .dark))
  }

  func testKey_differsBySchoolAndCoordinate() {
    XCTAssertNotEqual(key(id: "a"), key(id: "b"))
    XCTAssertNotEqual(key(lat: 36.13), key(lat: 37.0))
    XCTAssertNotEqual(key(width: 340), key(width: 390), "a wider card needs a wider render")
    XCTAssertEqual(key(), key())
  }

  func testLoader_cachesPerKey_andRendersLightAndDarkSeparately() async {
    let renders = Counter()
    let loader = SchoolMapSnapshotLoader { _, _ in
      renders.increment()
      return UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { _ in }
    }
    _ = await loader.load(key(scheme: .light))
    _ = await loader.load(key(scheme: .light))
    XCTAssertEqual(renders.count, 1, "same school + scheme renders once")
    _ = await loader.load(key(scheme: .dark))
    XCTAssertEqual(renders.count, 2, "dark mode must not reuse the light render")
    XCTAssertNotNil(loader.cachedImage(for: key(scheme: .dark)))
  }

  func testLoader_returnsFailed_andCachesNothing_whenRenderThrows() async {
    struct Boom: Error {}
    let loader = SchoolMapSnapshotLoader { _, _ in throw Boom() }
    let state = await loader.load(key())
    guard case .failed = state else { return XCTFail("expected .failed, got \(state)") }
    XCTAssertNil(loader.cachedImage(for: key()))
  }

  func testLoader_returnsLoadedImage_whenRenderSucceeds() async {
    let loader = SchoolMapSnapshotLoader { _, _ in UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { _ in } }
    let state = await loader.load(key())
    guard case .loaded = state else { return XCTFail("expected .loaded, got \(state)") }
  }

  func testAccessibilityLabel_includesSchoolAndLocation() {
    let label = SchoolMapText.accessibilityLabel(schoolName: "Wake Forest", location: "Winston-Salem, NC")
    XCTAssertTrue(label.contains("Wake Forest"))
    XCTAssertTrue(label.contains("Winston-Salem, NC"))
  }

  func testAccessibilityLabel_withoutLocation_stillNamesSchool() {
    let label = SchoolMapText.accessibilityLabel(schoolName: "Wake Forest", location: nil)
    XCTAssertTrue(label.contains("Wake Forest"))
    XCTAssertFalse(label.contains("nil"))
  }

  func testMapsURL_carriesCoordinateAndName() throws {
    let url = try XCTUnwrap(SchoolMapText.mapsURL(name: "Wake Forest", latitude: 36.133, longitude: -80.277))
    XCTAssertEqual(url.host, "maps.apple.com")
    XCTAssertTrue(url.absoluteString.contains("ll=36.133,-80.277"))
    XCTAssertTrue(url.absoluteString.contains("q=Wake%20Forest"))
  }

  // MARK: - On-screen fallback

  private func school() -> School {
    School(
      id: "1", userId: "u1", name: "Wake Forest", location: "Winston-Salem, NC", city: nil, state: nil,
      division: nil, conference: nil, ranking: nil, isFavorite: false, website: nil, faviconUrl: nil,
      twitterHandle: nil, instagramHandle: nil, ncaaId: nil, status: "interested", statusChangedAt: nil,
      notes: nil, pros: [], cons: [], offerDetails: nil, academicInfo: nil, amenities: nil,
      coachingPhilosophy: nil, coachingStyle: nil, recruitingApproach: nil, communicationStyle: nil,
      successMetrics: nil, familyUnitId: "f1", createdBy: nil, updatedBy: nil,
      createdAt: "2025-01-01T00:00:00Z", updatedAt: "2025-01-01T00:00:00Z"
    )
  }

  /// Hosts the view with an explicit colour scheme. `setScheme` swaps the root view for one of the same type, so the
  /// view keeps its identity and `@State`, the way a system appearance flip does.
  private final class HostedMap {
    let host: UIHostingController<AnyView>
    let window: UIWindow
    private let view: SchoolMapSnapshotView

    init(view: SchoolMapSnapshotView, scheme: ColorScheme) {
      self.view = view
      host = UIHostingController(rootView: AnyView(view.environment(\.colorScheme, scheme)))
      window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
      window.rootViewController = host
      window.makeKeyAndVisible()
      host.view.layoutIfNeeded()
    }

    func setScheme(_ scheme: ColorScheme) {
      host.rootView = AnyView(view.environment(\.colorScheme, scheme))
    }

    func close() { window.isHidden = true }

    /// RGB of the card's centre, 0-255. Solid-colour test images make light, dark and placeholder distinguishable.
    func centerPixel() -> Pixel {
      let size = host.view.bounds.size
      let format = UIGraphicsImageRendererFormat()
      format.scale = 1
      let frame = UIGraphicsImageRenderer(size: size, format: format).image { _ in
        host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
      }
      guard let cg = frame.cgImage,
        let context = CGContext(
          data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ),
        let bytes = context.data?.assumingMemoryBound(to: UInt8.self)
      else { return Pixel(r: -1, g: -1, b: -1) }
      // The context's origin is bottom-left: shifting the image puts its centre pixel on the single sampled pixel.
      context.draw(cg, in: CGRect(x: -cg.width / 2, y: -cg.height / 2, width: cg.width, height: cg.height))
      return Pixel(r: Int(bytes[0]), g: Int(bytes[1]), b: Int(bytes[2]))
    }
  }

  private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition(), Date() < deadline {
      RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }
  }

  private func labels(
    afterRendering render: @escaping SchoolMapSnapshotLoader.Renderer, until expected: String
  ) -> [String] {
    AccessibilityAutomation.require()
    let hosted = HostedMap(
      view: SchoolMapSnapshotView(
        school: school(), latitude: 36.13, longitude: -80.27, loader: SchoolMapSnapshotLoader(render: render)
      ),
      scheme: .light
    )
    defer { hosted.close() }
    var found: [String] = []
    waitUntil {
      found = collectLabels(hosted.host.view)
      return found.contains { $0.contains(expected) }
    }
    return found
  }

  private func collectLabels(_ root: Any) -> [String] {
    var found: [String] = []
    collect(root, into: &found)
    return found
  }

  private func collect(_ node: Any, into labels: inout [String]) {
    guard let object = node as? NSObject else { return }
    if let label = object.accessibilityLabel, !label.isEmpty { labels.append(label) }
    let count = object.accessibilityElementCount()
    if count != NSNotFound, count > 0 {
      for index in 0..<count {
        if let child = object.accessibilityElement(at: index) { collect(child, into: &labels) }
      }
    }
    object.accessibilityElements?.forEach { collect($0, into: &labels) }
    (object as? UIView)?.subviews.forEach { collect($0, into: &labels) }
  }

  func testView_showsUnavailableMessage_whenSnapshotFails() {
    struct Boom: Error {}
    let found = labels(afterRendering: { _, _ in throw Boom() }, until: "Map preview unavailable")
    XCTAssertTrue(found.contains { $0.contains("Map preview unavailable") }, "Got \(found)")
    XCTAssertTrue(found.contains { $0.contains("Wake Forest") }, "Fallback still names the school, got \(found)")
  }

  func testView_readsLocation_whenSnapshotSucceeds() {
    let found = labels(afterRendering: { _, _ in solidImage(.systemGreen) }, until: "Winston-Salem, NC")
    XCTAssertTrue(found.contains { $0.contains("Wake Forest") && $0.contains("Winston-Salem, NC") }, "Got \(found)")
    XCTAssertFalse(found.contains { $0.contains("Map preview unavailable") }, "Got \(found)")
  }

  // MARK: - Colour scheme flips while a render is in flight

  /// Lets a test hold the light render open, then finish it with an image or an error after the scheme has flipped.
  private final class LightRenderGate: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Never>?
    private var failsOnRelease = false
    private(set) var started = false
    private(set) var finished = false
    private(set) var lightWidth: CGFloat = 0

    func enter(width: CGFloat) async {
      await withCheckedContinuation { (next: CheckedContinuation<Void, Never>) in
        lock.lock()
        started = true
        lightWidth = width
        continuation = next
        lock.unlock()
      }
    }

    func release(failing: Bool) {
      lock.lock()
      failsOnRelease = failing
      let next = continuation
      continuation = nil
      lock.unlock()
      next?.resume()
    }

    var shouldFail: Bool { lock.lock(); defer { lock.unlock() }; return failsOnRelease }
    func markFinished() { lock.lock(); finished = true; lock.unlock() }
  }

  private struct LightRenderFailed: Error {}

  /// Dark key already cached, view opens in light (render in flight), scheme flips to dark, then the light render
  /// finishes. The view must keep showing the dark map: a stale light result may not overwrite it, and a render that
  /// fails after being cancelled may not replace a good image with the unavailable card.
  private func assertDarkMapSurvivesLateLightRender(lightRenderFails: Bool) {
    AccessibilityAutomation.require()
    let gate = LightRenderGate()
    let loader = SchoolMapSnapshotLoader { key, _ in
      guard !key.isDark else { return solidImage(.blue) }
      await gate.enter(width: CGFloat(key.width))
      defer { gate.markFinished() }
      if gate.shouldFail { throw LightRenderFailed() }
      return solidImage(.red)
    }
    let hosted = HostedMap(
      view: SchoolMapSnapshotView(school: school(), latitude: 36.13, longitude: -80.27, loader: loader),
      scheme: .light
    )
    defer { hosted.close() }

    waitUntil { gate.started }
    XCTAssertTrue(gate.started, "light render should be in flight")
    let darkKey = SchoolMapSnapshotKey(
      schoolId: "1", latitude: 36.13, longitude: -80.27, colorScheme: .dark, width: gate.lightWidth
    )
    let prewarmed = expectation(description: "dark key cached")
    Task { _ = await loader.load(darkKey); prewarmed.fulfill() }
    wait(for: [prewarmed], timeout: 5)
    XCTAssertNotNil(loader.cachedImage(for: darkKey), "dark key must be cached before the flip")

    hosted.setScheme(.dark)
    waitUntil { isBlue(hosted.centerPixel()) }
    XCTAssertTrue(isBlue(hosted.centerPixel()), "dark map should show once the scheme flips, got \(hosted.centerPixel())")

    gate.release(failing: lightRenderFails)
    waitUntil { gate.finished }
    XCTAssertTrue(gate.finished, "light render should have completed")
    RunLoop.main.run(until: Date().addingTimeInterval(0.4))

    XCTAssertTrue(isBlue(hosted.centerPixel()), "late light render overwrote the dark map, got \(hosted.centerPixel())")
    let found = collectLabels(hosted.host.view)
    XCTAssertFalse(found.contains { $0.contains("Map preview unavailable") }, "Got \(found)")
  }

  func testView_keepsDarkMap_whenCancelledLightRenderFinishesLate() {
    assertDarkMapSurvivesLateLightRender(lightRenderFails: false)
  }

  func testView_keepsDarkMap_whenCancelledLightRenderFailsLate() {
    assertDarkMapSurvivesLateLightRender(lightRenderFails: true)
  }
}

private struct Pixel: CustomStringConvertible {
  let r: Int
  let g: Int
  let b: Int
  var description: String { "rgb(\(r), \(g), \(b))" }
}

private func solidImage(_ color: UIColor) -> UIImage {
  let format = UIGraphicsImageRendererFormat()
  format.scale = 1
  format.opaque = true
  return UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4), format: format).image { context in
    color.setFill()
    context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
  }
}

private func isBlue(_ pixel: Pixel) -> Bool {
  pixel.b > 200 && pixel.r < 80 && pixel.g < 80
}
