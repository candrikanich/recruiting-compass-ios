import Foundation
import OSLog

private let logger = Logger(
  subsystem: "com.chrisandrikanich.TheRecruitingCompass",
  category: "OutreachReadiness"
)

/// The readiness check for the message being written, from what is saved now.
/// Mirrors web `useOutreachReadiness.ts`.
@Observable
@MainActor
final class OutreachReadinessViewModel {
  nonisolated deinit {}

  /// Nil until the family's saved choices are known, so saving one can't wipe the others.
  private(set) var notApplicable: [String]?
  private(set) var isSaving = false
  private(set) var saveFailed = false
  var isParent = false

  private let composer: QuickCommunicationViewModel
  private let profileService: any PublicProfileManaging
  /// Nil for the signed-in athlete's own profile.
  private var athleteId: String?
  private var accessToken: () async -> String? = { nil }

  init(composer: QuickCommunicationViewModel, profileService: (any PublicProfileManaging)? = nil) {
    self.composer = composer
    self.profileService = profileService ?? PublicProfileServiceImpl()
  }

  func load(athleteId: String?, accessToken: @escaping () async -> String?) async {
    self.athleteId = athleteId
    self.accessToken = accessToken
    // Nobody picked: a parent's own row would answer for the wrong person.
    guard !isParent || athleteId != nil else { return }
    do {
      notApplicable = try await profileService.fetchProfile(
        athleteId: athleteId, accessToken: accessToken())?.readinessNotApplicable
    } catch {
      logger.error("Load not applicable failed: \(error.localizedDescription)")
    }
  }

  var items: [ReadinessItem] {
    // An athlete's row always loads; without one nothing can be called missing.
    guard let context = composer.resolvedContext, let user = context.tables["users"], !user.isEmpty else { return [] }
    let prefs = context.prefs
    let sport = context.derived["sport"] ?? ""
    let scores = [prefs["gpa"] ?? user["gpa"], prefs["sat_score"], prefs["act_score"]]
    return OutreachReadiness.items(.init(
      name: user["full_name"] ?? "",
      canEditName: !isParent,
      gradYear: (user["graduation_year"] ?? prefs["graduation_year"]).flatMap(Int.init),
      sport: sport,
      position: context.derived["position"] ?? "",
      positionApplies: sport.isEmpty || !CanonicalPositions.positions(for: sport).isEmpty,
      metrics: context.metrics.map { .init(source: $0.source, recordedDate: $0.recordedDate) },
      films: composer.filmHealth,
      hasAcademics: scores.contains { $0.flatMap(Double.init).map { $0 > 0 } ?? false },
      programNote: composer.authoredValues["programNote"] ?? "",
      notApplicable: notApplicable ?? []))
  }

  func canSkip(_ item: ReadinessItem) -> Bool {
    notApplicable != nil && item.key.isSkippable && item.state != .done
  }

  func setApplies(_ key: ReadinessItem.Key, _ applies: Bool) async {
    guard let saved = notApplicable, !isSaving else { return }
    isSaving = true
    saveFailed = false
    defer { isSaving = false }
    guard await !composer.writeGate.blocksWrite() else { return }
    let others = saved.filter { $0 != key.rawValue }
    let next = applies ? others : others + [key.rawValue]
    do {
      try await profileService.updateProfile(
        UpdateProfilePayload(readinessNotApplicable: next, athleteId: athleteId), accessToken: accessToken())
      notApplicable = next
    } catch {
      logger.error("Save not applicable failed: \(error.localizedDescription)")
      saveFailed = true
    }
  }
}
