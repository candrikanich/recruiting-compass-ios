import Foundation

struct WhatsNewHighlight: Equatable, Sendable, Identifiable {
  let systemImage: String
  let title: String
  let detail: String

  var id: String { title }
}

struct WhatsNewRelease: Equatable, Sendable, Identifiable {
  let version: AppVersion
  let highlights: [WhatsNewHighlight]

  var id: AppVersion { version }
}

/// User-facing highlights shown once after upgrading to a version. Add an entry when a release has
/// something worth telling users about; versions without an entry upgrade silently.
/// Keep in sync with `fastlane/metadata/en-US/release_notes.txt` (see docs/RELEASE.md).
enum WhatsNewCatalog {
  static let releases: [WhatsNewRelease] = [
    WhatsNewRelease(
      version: AppVersion(major: 1, minor: 0, patch: 3),
      highlights: [
        WhatsNewHighlight(
          systemImage: "person.2",
          title: "Switch families",
          detail: "Parents in more than one family can now switch between them from the Dashboard."
        )
      ]
    ),
    WhatsNewRelease(
      version: AppVersion(major: 1, minor: 0, patch: 6),
      highlights: [
        WhatsNewHighlight(
          systemImage: "person.badge.plus",
          title: "Start before your athlete",
          detail: "Parents can sign up first, add a school and see next steps before their athlete joins."
        )
      ]
    ),
    WhatsNewRelease(
      version: AppVersion(major: 1, minor: 0, patch: 8),
      highlights: [
        WhatsNewHighlight(
          systemImage: "square.and.arrow.up",
          title: "Share your offers",
          detail: "Share an offer or commitment as an image: open the school and tap Share."
        )
      ]
    ),
    WhatsNewRelease(
      version: AppVersion(major: 1, minor: 0, patch: 10),
      highlights: [
        WhatsNewHighlight(
          systemImage: "eye",
          title: "Choose what's public",
          detail: "Show or hide athletic details and social links on your Public profile screen."
        )
      ]
    ),
    WhatsNewRelease(
      version: AppVersion(major: 1, minor: 0, patch: 11),
      highlights: [
        WhatsNewHighlight(
          systemImage: "bookmark",
          title: "Saved searches",
          detail: "Save a search on Schools or Coaches and bring it back from the new Saved menu."
        ),
        WhatsNewHighlight(
          systemImage: "magnifyingglass",
          title: "Search everything",
          detail: "Tap the magnifying glass on your Dashboard to find schools, coaches, interactions and events."
        )
      ]
    )
  ]
}
