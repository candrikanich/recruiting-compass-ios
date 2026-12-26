import SwiftUI

/// Static map image of the school; tapping opens Apple Maps. Replaces a live `Map`, which cost
/// 75-170 ms of main-thread time each time school detail opened.
struct SchoolMapSnapshotView: View {
  let school: School
  let latitude: Double
  let longitude: Double
  var loader: SchoolMapSnapshotLoader = .shared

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
    mapButton
      .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
      .task(id: key) {
        guard let key else { return }
        if let cached = loader.cachedImage(for: key) {
          state = .loaded(cached)
          return
        }
        state = .loading
        let result = await loader.load(key)
        // A scheme flip cancels this task; the replacement owns `state` from here.
        guard !Task.isCancelled else { return }
        state = result
      }
  }

  /// Failed state keeps the card's own text as its accessibility label so what VoiceOver reads is what is shown.
  @ViewBuilder
  private var mapButton: some View {
    if case .failed = state {
      card
    } else {
      card
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SchoolMapText.accessibilityLabel(schoolName: school.name, location: school.displayLocation))
        .accessibilityHint("Opens this location in Maps")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("school-map-snapshot")
    }
  }

  @ViewBuilder
  private var card: some View {
    Button(action: openInMaps) {
      content
        .frame(height: SchoolMapSnapshotLoader.height)
        .frame(maxWidth: .infinity)
        .background(Color(.systemGray6))
        .clipShape(.rect(cornerRadius: 12))
    }
    .buttonStyle(.plain)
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
          .accessibilityHidden(true)
        Text(school.name)
          .font(.brand(.headline))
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
