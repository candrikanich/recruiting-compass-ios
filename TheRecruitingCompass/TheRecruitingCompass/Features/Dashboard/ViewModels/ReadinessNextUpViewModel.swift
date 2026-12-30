import Foundation
import OSLog

private let logger = Logger(
  subsystem: "com.chrisandrikanich.TheRecruitingCompass",
  category: "ReadinessNextUp"
)

/// The readiness items the Next up list has no other source for. Profile basics and academics are setup steps
/// already, and the reason for writing belongs to one program. Mirrors web `useReadinessNextUp.ts`.
@Observable
@MainActor
final class ReadinessNextUpViewModel {
  nonisolated deinit {}

  private var openItems: [ReadinessItem] = []
  /// Whose items these are. Another athlete's never count as loaded.
  private var ownerId: String?

  private let performanceService: any PerformanceManaging
  private let videoLinksService: any VideoLinksManaging
  private let profileService: any PublicProfileManaging

  init(
    performanceService: (any PerformanceManaging)? = nil,
    videoLinksService: (any VideoLinksManaging)? = nil,
    profileService: (any PublicProfileManaging)? = nil
  ) {
    self.performanceService = performanceService ?? PerformanceServiceImpl(supabaseManager: .shared)
    self.videoLinksService = videoLinksService ?? VideoLinksServiceImpl(supabaseManager: .shared)
    self.profileService = profileService ?? PublicProfileServiceImpl()
  }

  func items(for athleteUserId: String?) -> [ReadinessItem] {
    athleteUserId == ownerId ? openItems : []
  }

  /// False until they've been read, or couldn't be.
  func isChecked(for athleteUserId: String?) -> Bool { athleteUserId == nil || athleteUserId == ownerId }

  func load(athleteUserId: String?, signedInUserId: String?, accessToken: () async -> String?) async {
    guard let athleteUserId else { return }
    var found: [ReadinessItem] = []
    do {
      found = try await open(
        athleteUserId, profileOf: athleteUserId == signedInUserId ? nil : athleteUserId, accessToken: accessToken)
    } catch {
      // Advice only: the rest of the list still stands without it.
      logger.warning("Readiness for Next up failed to load: \(error.localizedDescription)")
    }
    guard !Task.isCancelled else { return }
    openItems = found
    ownerId = athleteUserId
  }

  private func open(
    _ athleteUserId: String, profileOf athleteId: String?, accessToken: () async -> String?
  ) async throws -> [ReadinessItem] {
    async let fetchedMetrics = performanceService.fetchMetrics(userId: athleteUserId)
    async let fetchedFilms = videoLinksService.fetchVideoLinks(userId: athleteUserId)
    let (metrics, films) = try await (fetchedMetrics, fetchedFilms)

    func items(_ notApplicable: [String]) -> [ReadinessItem] {
      [
        OutreachReadiness.metric(
          metrics.map { .init(source: $0.source, recordedDate: $0.formattedDate) }, notApplicable: notApplicable),
        OutreachReadiness.video(films.map(\.healthStatus), notApplicable: notApplicable)
      ].filter { $0.state == .open }
    }
    guard !items([]).isEmpty else { return [] }
    // Without the family's choices, an item they ruled out could come back.
    let profile = try await profileService.fetchProfile(athleteId: athleteId, accessToken: accessToken())
    return profile.map { items($0.readinessNotApplicable ?? []) } ?? []
  }
}
