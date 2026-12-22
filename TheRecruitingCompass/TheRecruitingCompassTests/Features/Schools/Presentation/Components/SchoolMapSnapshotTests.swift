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
}
