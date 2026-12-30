import Foundation
import OSLog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "Resume")

/// The athlete's resume from what is saved now. Mirrors web `useResume.ts`.
@Observable
@MainActor
final class ResumeViewModel {
  nonisolated deinit {}

  let athleteId: String?
  let isParent: Bool
  let writeGate = WriteGate()
  /// Off to start with, every time: sharing a contact detail is a choice.
  var chosen: Set<Resume.ContactKey> = []
  private(set) var loadFailed = false
  private(set) var isSaving = false
  private(set) var saveError: String?
  /// Nil until loaded, and when the server can't save them.
  private(set) var activities: [ProfileActivity]?
  private var saved: Resume.Input?

  private let service: any ResumeManaging
  private let profileService: any PublicProfileManaging
  private let preferences: any PreferenceManaging
  private let videos: any VideoLinksManaging
  private let authManager: any AuthManaging
  /// The athlete belongs to the account that opened the screen.
  private let account: String?

  init(
    athleteId: String?, isParent: Bool,
    service: any ResumeManaging = ResumeServiceImpl(),
    profileService: any PublicProfileManaging = PublicProfileServiceImpl(),
    preferences: any PreferenceManaging = PreferenceServiceImpl(supabaseManager: .shared),
    videos: any VideoLinksManaging = VideoLinksServiceImpl(),
    authManager: any AuthManaging = AuthManager.shared
  ) {
    self.athleteId = athleteId
    self.isParent = isParent
    self.service = service
    self.profileService = profileService
    self.preferences = preferences
    self.videos = videos
    self.authManager = authManager
    account = authManager.user?.id
  }

  var resume: Resume? {
    saved.map { input in
      var input = input
      input.activities = activities ?? []
      return Resume(input, chosen: chosen)
    }
  }

  var contactOptions: [Resume.ContactOption] { saved.map { Resume.contactOptions($0.contact) } ?? [] }

  var canAddActivity: Bool { (activities?.count ?? 0) < ProfileActivity.maxCount }

  /// Safe to repeat: picks up edits made on another screen and keeps the contact choices.
  func load() async {
    guard let athleteId else { return }
    loadFailed = false
    do {
      async let account = service.fetchAccount(athleteId: athleteId)
      async let details: PlayerDetails? = preferences.fetchPreferences(category: .player, userId: athleteId)
      async let home: HomeLocation? = preferences.fetchPreferences(category: .location, userId: athleteId)
      async let metrics = service.fetchMetrics(athleteId: athleteId)
      async let films = videos.fetchVideoLinks(userId: athleteId)
      let profile = try await profileService.fetchProfile(athleteId: delegateId, accessToken: accessToken())
      guard let profile else { throw PublicProfileAPIError.notConfigured }
      var input = try await Self.input(
        account: account, details: details ?? .default, home: home ?? .default, metrics: metrics, films: films)
      input.awards = profile.awards
      saved = input
      activities = profile.activities
    } catch is CancellationError {
      return
    } catch {
      logger.error("Load resume failed: \(error.localizedDescription)")
      loadFailed = true
    }
  }

  /// Adds an activity, or replaces the one at `index`.
  func save(_ activity: ProfileActivity, at index: Int?) async -> Bool {
    guard var next = activities else { return false }
    if let index, next.indices.contains(index) { next[index] = activity } else { next.append(activity) }
    return await save(next)
  }

  func removeActivity(at index: Int) async -> Bool {
    guard var next = activities, next.indices.contains(index) else { return false }
    next.remove(at: index)
    return await save(next)
  }

  func clearSaveError() { saveError = nil }

  private func save(_ next: [ProfileActivity]) async -> Bool {
    guard !isSaving else { return false }
    isSaving = true
    saveError = nil
    defer { isSaving = false }
    guard await !writeGate.blocksWrite() else { return false }
    let cleaned = ProfileActivity.cleaned(next)
    do {
      try await profileService.updateProfile(
        UpdateProfilePayload(activities: cleaned, athleteId: delegateId), accessToken: accessToken())
      activities = cleaned
      return true
    } catch {
      logger.error("Save activities failed: \(error.localizedDescription)")
      saveError = await writeGate.explanation(for: error) ?? String(localized: "Couldn't save that. Try again.")
      return false
    }
  }

  /// Nil for the signed-in athlete's own profile.
  private var delegateId: String? { isParent ? athleteId : nil }

  private func accessToken() async -> String? {
    let token = await authManager.currentAccessToken()
    return authManager.user?.id == account ? token : nil
  }

  private static func input(
    account: ResumeAccount?, details: PlayerDetails, home: HomeLocation,
    metrics: [TemplateMetricRow], films: [VideoLink]
  ) -> Resume.Input {
    func first(_ values: String?...) -> String {
      values.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty } ?? ""
    }
    let positions = details.positions ?? []
    return Resume.Input(
      name: first(account?.fullName),
      gradYear: account?.graduationYear ?? details.graduationYear,
      sport: first(details.primarySport),
      positions: positions.isEmpty ? [first(details.primaryPosition)] : positions,
      school: first(details.schoolName, details.highSchool),
      clubTeam: first(details.clubTeam, details.travelTeamName),
      metrics: metrics,
      gpa: details.gpa, satScore: details.satScore, actScore: details.actScore,
      intendedMajor: first(details.intendedMajor),
      films: films.map { .init(url: $0.url, title: $0.title, health: $0.healthStatus) },
      contact: [
        .email: first(details.email, account?.email),
        .phone: first(details.phone),
        .hometown: [first(home.city), first(home.state)].filter { !$0.isEmpty }.joined(separator: ", "),
        .instagram: first(details.instagramHandle),
        .twitter: first(details.twitterHandle)
      ])
  }
}
