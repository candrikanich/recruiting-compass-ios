import MapKit
import SwiftUI
import UIKit

/// Everything that changes how the snapshot looks: a render for one key is never reused for another.
struct SchoolMapSnapshotKey: Hashable {
  let schoolId: String
  let latitude: Double
  let longitude: Double
  let isDark: Bool
  let width: Int

  init(schoolId: String, latitude: Double, longitude: Double, colorScheme: ColorScheme, width: CGFloat) {
    self.schoolId = schoolId
    self.latitude = latitude
    self.longitude = longitude
    self.isDark = colorScheme == .dark
    self.width = Int(width.rounded())
  }

  var coordinate: CLLocationCoordinate2D {
    CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
  }
}

enum SchoolMapSnapshotState {
  case loading
  case loaded(UIImage)
  case failed
}

enum SchoolMapText {
  static func accessibilityLabel(schoolName: String, location: String?) -> String {
    guard let location, !location.isEmpty else {
      return String(localized: "Map showing \(schoolName) location")
    }
    return String(localized: "Map showing \(schoolName) location, \(location)")
  }

  static func mapsURL(name: String, latitude: Double, longitude: Double) -> URL? {
    var components = URLComponents(string: "https://maps.apple.com/")
    components?.queryItems = [
      URLQueryItem(name: "ll", value: "\(latitude),\(longitude)"),
      URLQueryItem(name: "q", value: name)
    ]
    return components?.url
  }
}

/// Renders once per key; later opens of the same school and appearance come from memory.
@MainActor
final class SchoolMapSnapshotLoader {
  typealias Renderer = @Sendable (SchoolMapSnapshotKey, CGFloat) async throws -> UIImage

  nonisolated deinit {}

  static let shared = SchoolMapSnapshotLoader(render: SchoolMapSnapshotLoader.renderWithMapKit)

  static let height: CGFloat = 200

  private let render: Renderer
  private let cache = NSCache<WrapperKey, UIImage>()

  init(render: @escaping Renderer) {
    self.render = render
  }

  func cachedImage(for key: SchoolMapSnapshotKey) -> UIImage? {
    cache.object(forKey: WrapperKey(key))
  }

  func load(_ key: SchoolMapSnapshotKey) async -> SchoolMapSnapshotState {
    if let image = cachedImage(for: key) { return .loaded(image) }
    do {
      let image = try await render(key, Self.height)
      cache.setObject(image, forKey: WrapperKey(key))
      return .loaded(image)
    } catch {
      return .failed
    }
  }

  private final class WrapperKey: NSObject {
    let key: SchoolMapSnapshotKey
    init(_ key: SchoolMapSnapshotKey) { self.key = key }
    override var hash: Int { key.hashValue }
    override func isEqual(_ object: Any?) -> Bool { (object as? WrapperKey)?.key == key }
  }

  /// MKMapSnapshotter renders off the main thread; the pin is drawn on the same background task.
  private static let renderWithMapKit: Renderer = { key, height in
    let options = MKMapSnapshotter.Options()
    options.region = MKCoordinateRegion(
      center: key.coordinate,
      span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)
    )
    options.size = CGSize(width: CGFloat(key.width), height: height)
    options.traitCollection = UITraitCollection(userInterfaceStyle: key.isDark ? .dark : .light)
    let snapshot = try await MKMapSnapshotter(options: options).start()
    let point = snapshot.point(for: key.coordinate)
    return UIGraphicsImageRenderer(size: snapshot.image.size).image { _ in
      snapshot.image.draw(at: .zero)
      let config = UIImage.SymbolConfiguration(pointSize: 32, weight: .semibold)
      let pin = UIImage(systemName: "mappin.circle.fill", withConfiguration: config)?
        .withTintColor(.systemRed, renderingMode: .alwaysOriginal)
      pin?.draw(at: CGPoint(x: point.x - (pin?.size.width ?? 0) / 2, y: point.y - (pin?.size.height ?? 0) / 2))
    }
  }
}
