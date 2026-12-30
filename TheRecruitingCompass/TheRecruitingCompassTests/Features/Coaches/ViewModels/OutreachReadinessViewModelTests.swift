import XCTest
@testable import TheRecruitingCompass

/// The checklist from saved data, for a swimmer (individual sport) and a baseball player (team sport).
@MainActor
final class OutreachReadinessViewModelTests: XCTestCase {
  nonisolated deinit {}

  private let profiles = MockPublicProfileManaging()
  private let videos = MockVideoLinksService()

  private func makeSUT(
    _ context: SavedAthlete, isParent: Bool = false, athleteId: String? = nil
  ) async -> (OutreachReadinessViewModel, QuickCommunicationViewModel) {
    let composer = QuickCommunicationViewModel(
      coach: Coach(id: "c1", firstName: "Sam", lastName: "Smith", email: "coach@example.edu", phone: nil,
                   position: "Head coach", schoolId: "s1", createdAt: "", updatedAt: ""),
      schoolName: "Lakeshore University", templatesService: MockCommunicationTemplatesService(),
      interactionsService: MockInteractionsService(), coachesService: MockCoachesService(),
      videoLinksService: videos, contextService: context, schoolsService: MockSchoolsService(),
      guardianService: MockGuardianService())
    composer.configureContext(loggedBy: "u1", familyUnitId: "f1", athleteUserId: "a1", accessToken: { "tok" })
    await composer.loadResolverInputs()
    await composer.loadVideoLinks()
    let sut = OutreachReadinessViewModel(composer: composer, profileService: profiles)
    sut.isParent = isParent
    await sut.load(athleteId: athleteId, accessToken: { "tok" })
    return (sut, composer)
  }

  private func states(_ sut: OutreachReadinessViewModel) -> [String] {
    sut.items.map { "\($0.key.rawValue):\($0.state.rawValue)" }
  }

  private func profile(notApplicable: [String]?) -> PlayerProfile {
    var profile = PlayerProfile(
      id: "p1", userId: "a1", familyUnitId: "f1", hashSlug: "abc123", isPublished: false, headerColor: "slate",
      createdAt: "", updatedAt: "")
    profile.readinessNotApplicable = notApplicable
    return profile
  }

  func test_emptyProfile_everythingIsOpen() async {
    let (sut, _) = await makeSUT(SavedAthlete())
    XCTAssertEqual(
      states(sut), ["basics:open", "metric:open", "video:open", "academics:open", "programNote:open"])
  }

  func test_completeBaseballPlayer_isDoneOnceTheReasonIsWritten() async throws {
    _ = try await videos.createVideoLink(.init(
      userId: "a1", familyUnitId: "f1", platform: .hudl, url: "https://hudl.example/v/1", title: nil, position: 0))
    let (sut, composer) = await makeSUT(.baseball)
    XCTAssertEqual(sut.items.filter { $0.state != .done }.map(\.key), [.programNote])
    composer.authoredValues["programNote"] = "Your staff has developed three infielders in four years."
    XCTAssertTrue(sut.items.allSatisfy { $0.state == .done })
  }

  func test_swimmerWithoutVideo_canMarkItNotApplicable_andTakeItBack() async {
    profiles.stubProfile = profile(notApplicable: ["academics"])
    let (sut, _) = await makeSUT(.swimming)
    XCTAssertEqual(states(sut).filter { $0.hasPrefix("video") }, ["video:open"])

    await sut.setApplies(.video, false)
    XCTAssertEqual(profiles.updatedPayloads.last?.readinessNotApplicable, ["academics", "video"])
    XCTAssertEqual(states(sut).filter { $0.hasPrefix("video") }, ["video:notApplicable"])

    await sut.setApplies(.video, true)
    XCTAssertEqual(profiles.updatedPayloads.last?.readinessNotApplicable, ["academics"])
    XCTAssertEqual(states(sut).filter { $0.hasPrefix("video") }, ["video:open"])
  }

  func test_failedSave_saysSo_andKeepsTheItemOpen() async {
    profiles.stubProfile = profile(notApplicable: [])
    let (sut, _) = await makeSUT(.swimming)
    profiles.updateError = PublicProfileAPIError.server(500)
    await sut.setApplies(.video, false)
    XCTAssertTrue(sut.saveFailed)
    XCTAssertEqual(states(sut).filter { $0.hasPrefix("video") }, ["video:open"])
  }

  func test_unknownChoices_cannotBeSaved_soNoneAreWiped() async {
    profiles.stubProfile = profile(notApplicable: nil)
    let (sut, _) = await makeSUT(.swimming)
    XCTAssertFalse(sut.items.contains(where: sut.canSkip))
    await sut.setApplies(.video, false)
    XCTAssertTrue(profiles.attemptedPayloads.isEmpty)
  }

  func test_videosThatCouldNotLoad_areNotCalledMissing() async {
    videos.fetchError = URLError(.timedOut)
    let (sut, _) = await makeSUT(.swimming)
    XCTAssertFalse(sut.items.contains { $0.key == .video })
  }

  func test_profileThatCouldNotLoad_showsNothing() async {
    let (sut, _) = await makeSUT(SavedAthlete(isLoaded: false))
    XCTAssertTrue(sut.items.isEmpty)
  }

  func test_parent_savesToTheAthletesProfile_andIsNotSentToTheirOwnName() async {
    profiles.stubProfile = profile(notApplicable: [])
    let (sut, _) = await makeSUT(SavedAthlete(), isParent: true, athleteId: "a1")
    XCTAssertEqual(sut.items.first?.fix, .profile(.basics))
    await sut.setApplies(.metric, false)
    XCTAssertEqual(profiles.fetchedAthleteIds, ["a1"])
    XCTAssertEqual(profiles.updatedPayloads.last?.athleteId, "a1")
  }

  func test_parentWithNoAthlete_neverReadsTheirOwnProfile() async {
    _ = await makeSUT(SavedAthlete(), isParent: true)
    XCTAssertTrue(profiles.fetchedAthleteIds.isEmpty)
  }

  func test_savedChoices_travelUnderTheServersName() throws {
    let body = try JSONEncoder().encode(UpdateProfilePayload(readinessNotApplicable: ["video"], athleteId: "a1"))
    let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
    XCTAssertEqual(json["readiness_not_applicable"] as? [String], ["video"])
    XCTAssertEqual(Set(json.keys), ["readiness_not_applicable", "athleteId"])
    let encoded = try JSONEncoder().encode(profile(notApplicable: ["video"]))
    XCTAssertEqual(
      try JSONDecoder().decode(PlayerProfile.self, from: encoded).readinessNotApplicable, ["video"])
  }
}

private struct SavedAthlete: TemplateContextProviding {
  var user: [String: String] = [:]
  var prefs: [String: String] = [:]
  var derived: [String: String] = [:]
  var metrics: [TemplateMetricRow] = []
  var isLoaded = true

  static let baseball = SavedAthlete(
    user: ["full_name": "Sam Rivera", "graduation_year": "2028"], prefs: ["gpa": "3.6"],
    derived: ["sport": "Baseball", "position": "SS/3B"],
    metrics: [.init(metricType: "exit_velo", value: 88, recordedDate: "2026-11-14", source: "HitTrax")])
  static let swimming = SavedAthlete(
    user: ["full_name": "Lee Park", "graduation_year": "2027"], prefs: ["act_score": "27"],
    derived: ["sport": "Swimming", "position": "100 Butterfly"],
    metrics: [.init(metricType: "100_fly", value: 53.2, recordedDate: "2026-12-05", source: "Official results")])

  func buildContext(coach: Coach, school: School?, athleteUserId: String?,
                    authored: [String: String], now: Date) async -> ResolverContext {
    ResolverContext(
      tables: ["users": isLoaded ? user.merging(["id": "a1"]) { $1 } : [:]], prefs: prefs, locationPrefs: [:],
      authored: authored, derived: derived, metrics: metrics, events: [], now: now)
  }
}
