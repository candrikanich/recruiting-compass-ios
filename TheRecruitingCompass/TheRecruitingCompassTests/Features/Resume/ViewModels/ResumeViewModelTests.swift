import XCTest
@testable import TheRecruitingCompass

private final class MockResumeService: ResumeManaging, @unchecked Sendable {
  var account: ResumeAccount? = ResumeAccount(fullName: "Lee Nguyen", email: "lee@example.com", graduationYear: 2027)
  var metrics: [TemplateMetricRow] = []
  var error: Error?

  func fetchAccount(athleteId: String) async throws -> ResumeAccount? {
    if let error { throw error }
    return account
  }

  func fetchMetrics(athleteId: String) async throws -> [TemplateMetricRow] { metrics }
}

@MainActor
final class ResumeViewModelTests: XCTestCase {
  nonisolated deinit {}

  private let service = MockResumeService()
  private let profiles = MockPublicProfileManaging()
  private let preferences = MockPreferenceService()
  private let auth = MockAuthManager()

  override func setUp() async throws {
    var details = PlayerDetails.default
    details.primarySport = "Swimming"
    details.primaryPosition = "Butterfly"
    details.highSchool = "Lakeview High School"
    details.phone = "4805550142"
    preferences.stubbedPlayerDetails = details
    profiles.stubProfile = profile(activities: [])
  }

  private func profile(activities: [ProfileActivity]?) -> PlayerProfile {
    var profile = PlayerProfile(
      id: "p1", userId: "a1", familyUnitId: "f1", hashSlug: "abc123", isPublished: false, headerColor: "slate",
      awards: [ProfileAward(title: "Team captain", year: 2026)], createdAt: "", updatedAt: "")
    profile.activities = activities
    return profile
  }

  private func makeSUT(isParent: Bool = false, athleteId: String? = "a1") -> ResumeViewModel {
    ResumeViewModel(
      athleteId: athleteId, isParent: isParent, service: service, profileService: profiles,
      preferences: preferences, videos: MockVideoLinksService(), authManager: auth)
  }

  private let club = ProfileActivity(kind: .extracurricular, title: "Student council", detail: "")

  func test_load_buildsFromSavedData_withContactOff() async {
    let sut = makeSUT()
    await sut.load()
    XCTAssertEqual(sut.resume?.name, "Lee Nguyen")
    XCTAssertEqual(sut.resume?.headline, "Class of 2027 · Swimming · Butterfly")
    XCTAssertEqual(sut.resume?.teams, "Lakeview High School")
    XCTAssertEqual(sut.resume?.sections.map(\.key), [.awards])
    XCTAssertEqual(sut.contactOptions.map(\.text), ["lee@example.com", "(480) 555-0142"])
  }

  func test_reload_keepsContactChoices_andPicksUpEdits() async {
    let sut = makeSUT()
    await sut.load()
    sut.chosen = [.phone]
    preferences.stubbedPlayerDetails?.gpa = 3.6
    await sut.load()
    XCTAssertEqual(sut.resume?.sections.map(\.key), [.contact, .academics, .awards])
  }

  func test_parent_readsAndSavesTheAthletesProfile() async {
    let sut = makeSUT(isParent: true)
    await sut.load()
    let didSave = await sut.save(club, at: nil)
    XCTAssertTrue(didSave)
    XCTAssertEqual(profiles.fetchedAthleteIds, ["a1"])
    XCTAssertEqual(profiles.updatedPayloads, [UpdateProfilePayload(activities: [club], athleteId: "a1")])
    XCTAssertEqual(preferences.fetchedUserIds, ["a1", "a1"])
  }

  func test_athlete_savesTheirOwnRow() async {
    let sut = makeSUT()
    await sut.load()
    _ = await sut.save(club, at: nil)
    XCTAssertEqual(profiles.updatedPayloads.first?.athleteId, nil)
    XCTAssertEqual(sut.resume?.sections.map(\.key), [.awards, .extracurriculars])
  }

  func test_parentWithNoAthlete_loadsNothing() async {
    let sut = makeSUT(isParent: true, athleteId: nil)
    await sut.load()
    XCTAssertNil(sut.resume)
    XCTAssertTrue(profiles.fetchedAthleteIds.isEmpty)
  }

  func test_loadFailure_isShown_notAnEmptyResume() async {
    service.error = URLError(.notConnectedToInternet)
    let sut = makeSUT()
    await sut.load()
    XCTAssertTrue(sut.loadFailed)
    XCTAssertNil(sut.resume)
  }

  func test_missingProfile_isAFailure() async {
    profiles.stubProfile = nil
    let sut = makeSUT()
    await sut.load()
    XCTAssertTrue(sut.loadFailed)
  }

  func test_failedSave_keepsTheSavedList_andSaysSo() async {
    profiles.stubProfile = profile(activities: [club])
    profiles.updateError = URLError(.timedOut)
    let sut = makeSUT()
    await sut.load()
    let didRemove = await sut.removeActivity(at: 0)
    XCTAssertFalse(didRemove)
    XCTAssertEqual(sut.activities, [club])
    XCTAssertNotNil(sut.saveError)
  }

  func test_editAndRemove_replaceTheWholeList() async {
    profiles.stubProfile = profile(activities: [club])
    let sut = makeSUT()
    await sut.load()
    let service = ProfileActivity(kind: .service, title: " Beach cleanup ", detail: "")
    _ = await sut.save(service, at: 0)
    XCTAssertEqual(sut.activities, [ProfileActivity(kind: .service, title: "Beach cleanup", detail: "")])
    _ = await sut.removeActivity(at: 0)
    XCTAssertEqual(profiles.updatedPayloads.last?.activities, [])
  }

  func test_olderServer_cantSaveActivities() async {
    profiles.stubProfile = profile(activities: nil)
    let sut = makeSUT()
    await sut.load()
    let didSave = await sut.save(club, at: nil)
    XCTAssertFalse(didSave)
    XCTAssertTrue(profiles.attemptedPayloads.isEmpty)
  }

  func test_readOnlyPlan_sendsNothing() async {
    let sut = makeSUT()
    sut.writeGate.isReadOnly = { true }
    await sut.load()
    let didSave = await sut.save(club, at: nil)
    XCTAssertFalse(didSave)
    XCTAssertTrue(profiles.attemptedPayloads.isEmpty)
  }
}
