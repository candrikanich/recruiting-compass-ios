#if DEBUG
import SwiftUI

/// Debug-only launch target (`--skeleton-gallery "<label>"`). The list screens only reach their loading state
/// with a live backend, so UI tests and screenshots use this instead: the same `LoadableContent` + `SkeletonListView`
/// the screens render, under a navigation title like theirs, with no auth, Supabase or analytics.
/// Compiled out of Release.
struct SkeletonGalleryApp: App {
  var body: some Scene {
    WindowGroup {
      SkeletonGalleryView(
        label: LaunchEnvironment.skeletonGalleryLabel(arguments: ProcessInfo.processInfo.arguments) ?? ""
      )
    }
  }
}

struct SkeletonGalleryView: View {
  let label: String
  private let probing = ProcessInfo.processInfo.arguments.contains("--voiceover-probe")
  @State private var focusable = ""

  private var title: String {
    label.replacingOccurrences(of: "Loading ", with: "").capitalized
  }

  var body: some View {
    NavigationStack {
      LoadableContent(isLoading: true, isEmpty: true, skeleton: SkeletonListView(label: label)) {
        Color.clear
      } content: {
        Color.clear
      }
      .background(Color.Surface.background)
      .navigationTitle(title)
      .overlay(alignment: .bottom) {
        if probing {
          Text(focusable)
            .font(.caption2)
            .accessibilityIdentifier(VoiceOverProbe.reportIdentifier)
        }
      }
      .task {
        guard probing else { return }
        try? await Task.sleep(for: .seconds(1))
        focusable = VoiceOverProbe.focusableLabels().joined(separator: "|")
      }
    }
  }
}
#endif
