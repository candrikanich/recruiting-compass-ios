import SwiftUI

/// Static map image of the school; tapping opens Apple Maps. Replaces a live `Map`, which cost
/// 75-170 ms of main-thread time each time school detail opened.
struct SchoolMapSnapshotView: View {
  let school: School
  let latitude: Double
  let longitude: Double

  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.openURL) private var openURL
  @State private var width: CGFloat = 0
  @State private var state: SchoolMapSnapshotState = .loading

  private var key: SchoolMapSnapshotKey? {
    guard width > 0 else { return nil }
    return SchoolMapSnapshotKey(
      schoolId: school.id, latitude: latitude, longitude: longitude, colorScheme: colorScheme, width: width
    )
  }

  var body: some View {
    Button(action: openInMaps) {
      content
        .frame(height: SchoolMapSnapshotLoader.height)
        .frame(maxWidth: .infinity)
        .background(Color(.systemGray6))
        .clipShape(.rect(cornerRadius: 12))
    }
    .buttonStyle(.plain)
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    .task(id: key) {
      guard let key else { return }
      if let cached = SchoolMapSnapshotLoader.shared.cachedImage(for: key) {
        state = .loaded(cached)
        return
      }
      state = .loading
      state = await SchoolMapSnapshotLoader.shared.load(key)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(SchoolMapText.accessibilityLabel(schoolName: school.name, location: school.displayLocation))
    .accessibilityHint("Opens this location in Maps")
    .accessibilityAddTraits(.isButton)
    .accessibilityIdentifier("school-map-snapshot")
  }

  @ViewBuilder
  private var content: some View {
    switch state {
    case .loaded(let image):
      Image(uiImage: image)
        .resizable()
        .scaledToFill()
    case .loading:
      ProgressView()
    case .failed:
      VStack(spacing: 8) {
        Image(systemName: "map")
          .font(.brand(.largeTitle))
          .foregroundStyle(.secondary)
        Text("Map preview unavailable")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        Text("Tap to open in Maps")
          .font(.brand(.caption))
          .foregroundStyle(.tertiary)
      }
    }
  }

  private func openInMaps() {
    guard let url = SchoolMapText.mapsURL(name: school.name, latitude: latitude, longitude: longitude) else { return }
    openURL(url)
  }
}
