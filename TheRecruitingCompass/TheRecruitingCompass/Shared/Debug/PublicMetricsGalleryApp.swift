#if DEBUG
import SwiftUI
import UIKit

/// Debug-only launch target (`--public-metrics-gallery`, optional `--public-metrics-unsourced`,
/// `--public-metrics-load-fails`): the real public profile tab over stub services and a made-up athlete, so UI tests
/// read the preview without auth or a backend. Compiled out of Release.
struct PublicMetricsGalleryApp: App {
  var body: some Scene {
    WindowGroup { PublicMetricsGalleryView() }
  }
}

struct PublicMetricsGalleryView: View {
  @State private var viewModel: PublicProfileViewModel

  init() {
    let arguments = ProcessInfo.processInfo.arguments
    let service = MockPublicProfileManaging()
    service.stubProfile = PlayerProfile(
      id: "p1", userId: "athlete-1", familyUnitId: "f1", hashSlug: "demo", isPublished: false,
      headerColor: "slate", showAthletic: true, createdAt: "", updatedAt: ""
    )
    let metrics = GalleryMetrics(
      fails: arguments.contains("--public-metrics-load-fails"),
      unsourcedOnly: arguments.contains("--public-metrics-unsourced"))
    _viewModel = State(initialValue: PublicProfileViewModel(
      service: service, authManager: AuthManager.shared, targetUserId: "athlete-1",
      preferenceService: GalleryPreferences(), videoLinksService: GalleryVideoLinks(),
      photoService: GalleryPhoto(), metricsService: metrics, isConfigured: true))
  }

  var body: some View {
    PublicTab(profileViewModel: viewModel)
  }
}

/// The ERA has no source on the first read and has one afterwards, as if the athlete added it in Performance.
private final class GalleryMetrics: ResumeManaging, @unchecked Sendable {
  private let fails: Bool
  private let unsourcedOnly: Bool
  private var reads = 0

  init(fails: Bool, unsourcedOnly: Bool) {
    self.fails = fails
    self.unsourcedOnly = unsourcedOnly
  }

  func fetchAccount(athleteId: String) async throws -> ResumeAccount? { nil }

  func fetchMetrics(athleteId: String) async throws -> [TemplateMetricRow] {
    if fails { throw URLError(.notConnectedToInternet) }
    reads += 1
    let rows = [
      row("velocity", 84, "2026-03-01", "Team stats", primary: true),
      row("exit_velo", 91, "2026-10-04", "Official results"),
      row("batting_avg", 0.41, "2026-05-02", "Coach", verified: true),
      row("sixty_time", 6.9, "2026-09-01", "Self-reported"),
      row("pop_time", 1.95, "2026-02-01", "Coach"),
      row("era", 2.1, "2026-01-15", reads > 1 ? "Coach" : nil)
    ]
    return unsourcedOnly ? [row("era", 2.1, "2026-09-15", nil)] : rows
  }

  private func row(
    _ type: String, _ value: Double, _ recorded: String, _ source: String?,
    primary: Bool = false, verified: Bool = false
  ) -> TemplateMetricRow {
    TemplateMetricRow(
      metricType: type, value: value, isPrimary: primary, verified: verified, recordedDate: recorded, source: source)
  }
}

private struct GalleryPreferences: PreferenceManaging {
  func fetchPreferences<T: Codable>(category: PreferenceCategory, userId: String?) async throws -> T? {
    PlayerDetails(graduationYear: 2028, highSchool: "Mesa Ridge High School", primarySport: "Baseball",
                  ncaaId: "0000000000") as? T
  }
  func savePreferences<T: Codable>(category: PreferenceCategory, userId: String?, data: T) async throws -> T { data }
  func deletePreferences(category: PreferenceCategory) async throws {}
}

private struct GalleryVideoLinks: VideoLinksManaging {
  func fetchVideoLinks(userId: String) async throws -> [VideoLink] { [] }
  func hasVideoLink(userId: String) async throws -> Bool { false }
  func createVideoLink(_ request: VideoLinkCreateRequest) async throws -> VideoLink { throw URLError(.unsupportedURL) }
  func updateVideoLink(id: String, userId: String, _ request: VideoLinkUpdateRequest) async throws -> VideoLink {
    throw URLError(.unsupportedURL)
  }
  func deleteVideoLink(id: String, userId: String) async throws {}
}

private struct GalleryPhoto: ProfilePhotoManaging {
  func upload(image: UIImage, userId: String) async throws -> String { "" }
  func delete(userId: String, currentPhotoURL: String) async throws {}
  func currentPhotoURL(userId: String) async throws -> String? { nil }
  func fullName(userId: String) async throws -> String? { "Casey Rivers" }
}
#endif
