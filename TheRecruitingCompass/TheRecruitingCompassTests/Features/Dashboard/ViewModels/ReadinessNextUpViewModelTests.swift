import XCTest
@testable import TheRecruitingCompass

@MainActor
final class ReadinessNextUpViewModelTests: XCTestCase {
  nonisolated deinit {}

  private let performance = MockPerformanceService()
  private let videos = MockVideoLinksService()
  private let profiles = MockPublicProfileManaging()
  private lazy var sut = ReadinessNextUpViewModel(
    performanceService: performance, videoLinksService: videos, profileService: profiles)

  private func load(_ athlete: String? = "a1", signedIn: String = "a1") async {
    await sut.load(athleteUserId: athlete, signedInUserId: signedIn, accessToken: { "tok" })
  }

  private func stubProfile(notApplicable: [String]) {
    var profile = PlayerProfile(
      id: "p1", userId: "a1", familyUnitId: "f1", hashSlug: "abc123", isPublished: false, headerColor: "slate",
      createdAt: "", updatedAt: "")
    profile.readinessNotApplicable = notApplicable
    profiles.stubProfile = profile
  }

  func test_nothingSaved_suggestsAMetricAndAVideo() async {
    stubProfile(notApplicable: [])
    XCTAssertFalse(sut.isChecked(for: "a1"))
    await load()
    XCTAssertEqual(sut.items(for: "a1").map(\.key), [.metric, .video])
    XCTAssertTrue(sut.isChecked(for: "a1"))
  }

  func test_itemsTheFamilyRuledOut_stayOut() async {
    stubProfile(notApplicable: ["video"])
    await load()
    XCTAssertEqual(sut.items(for: "a1").map(\.key), [.metric])
  }

  func test_unknownChoices_orAFailedRead_suggestNothing_andNeverHoldTheListUp() async {
    await load()
    XCTAssertEqual(sut.items(for: "a1"), [])
    stubProfile(notApplicable: [])
    performance.shouldSucceed = false
    await load()
    XCTAssertEqual(sut.items(for: "a1"), [])
    XCTAssertTrue(sut.isChecked(for: "a1"))
  }

  func test_oneAthletesItems_neverShowForAnother() async {
    stubProfile(notApplicable: [])
    await load()
    XCTAssertEqual(sut.items(for: "a2"), [])
    XCTAssertFalse(sut.isChecked(for: "a2"))
  }

  func test_parentReadsTheAthletesProfile_theAthleteTheirOwn() async {
    stubProfile(notApplicable: [])
    await load("a1", signedIn: "parent")
    await load("a1", signedIn: "a1")
    XCTAssertEqual(profiles.fetchedAthleteIds, ["a1", nil])
  }
}
