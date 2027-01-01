import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// ios#1060: the card on the real school page, for a parent viewing an athlete, read the way VoiceOver would.
final class SchoolDetailRecruitingPeriodTests: SkeletonScreenTestCase {
  nonisolated deinit {}

  private let title = "What coaches can do right now"
  private let disclaimer = "Rules change. Confirm with the NCAA or the school."
  private let failure = "Couldn't load the athlete's details. Check your connection and try again."

  func test_schoolPage_showsTheCard_readFromTheAthlete_inOneColumnAndTwo() async {
    for width in [390.0, 1000.0] {
      let preferences = MockPreferenceService()
      preferences.stubbedPlayerDetails = PlayerDetails.default
      let window = hostSchool(preferences: preferences, width: width)
      defer { window.isHidden = true }

      let labels = await reachable(in: window) { $0.contains(self.disclaimer) }

      XCTAssertEqual(labels.filter { $0 == title }.count, 1, "width \(width): \(labels)")
      XCTAssertTrue(labels.contains(disclaimer), "width \(width): \(labels)")
      // The school is Division III, so the school's division reached the card.
      XCTAssertTrue(labels.contains("Division III has no recruiting calendar, but contact rules still apply."), "\(labels)")
      XCTAssertTrue(preferences.fetchedUserIds.contains(ParentViewingAthleteFixture.athleteUserId))
      XCTAssertFalse(preferences.fetchedUserIds.contains(ParentViewingAthleteFixture.parentUserId))
    }
  }

  /// A parent whose athlete we couldn't read: "Try again" reads the family again, then the athlete.
  func test_schoolPage_tryAgain_readsTheFamilyAgain_beforeTheAthlete() async throws {
    let familyService = MockFamilyService()
    let athletesFamily = ParentViewingAthleteFixture.makeFamilyManager(authManager: mockAuth, familyService: familyService)
    let parent = try XCTUnwrap(athletesFamily.currentMember)
    let everyone = athletesFamily.familyMembers
    athletesFamily.familyMembers = [parent]
    athletesFamily.selectedAthleteId = nil
    familyService.shouldSucceed = false
    await athletesFamily.loadFamilyData()
    XCTAssertTrue(athletesFamily.didLastReadFail)

    let preferences = MockPreferenceService()
    preferences.stubbedPlayerDetails = PlayerDetails.default
    let window = hostSchool(preferences: preferences, width: 390, family: athletesFamily)
    defer { window.isHidden = true }
    let failed = await reachable(in: window) { $0.contains("Try again") }
    XCTAssertTrue(failed.contains(failure), "\(failed)")
    XCTAssertFalse(failed.contains(disclaimer))

    familyService.shouldSucceed = true
    familyService.stubbedCurrentMember = parent
    familyService.stubbedFamilyMembers = everyone
    let button = VoiceOverProbe.focusableElements(in: window).first { $0.accessibilityLabel == "Try again" }
    XCTAssertTrue(try XCTUnwrap(button).accessibilityActivate())

    let labels = await reachable(in: window) { $0.contains(self.disclaimer) }
    XCTAssertTrue(labels.contains(disclaimer), "\(labels)")
    XCTAssertTrue(preferences.fetchedUserIds.contains(ParentViewingAthleteFixture.athleteUserId))
    XCTAssertFalse(preferences.fetchedUserIds.contains(ParentViewingAthleteFixture.parentUserId))
  }

  private func hostSchool(
    preferences: MockPreferenceService, width: Double, family screenFamily: FamilyManager? = nil
  ) -> UIWindow {
    let family = screenFamily ?? self.family
    let schools = MockSchoolsService()
    schools.stubbedSchool = School(
      id: "s1", userId: "user-1", name: "Example State University", location: "City, ST", city: "City", state: "ST",
      division: "D3", conference: nil, ranking: nil, isFavorite: false, website: nil,
      faviconUrl: nil, twitterHandle: nil, instagramHandle: nil, ncaaId: nil, status: "interested",
      statusChangedAt: nil, notes: nil, pros: [], cons: [], offerDetails: nil,
      academicInfo: nil, amenities: nil, coachingPhilosophy: nil, coachingStyle: nil,
      recruitingApproach: nil, communicationStyle: nil, successMetrics: nil,
      familyUnitId: ParentViewingAthleteFixture.familyUnitId, createdBy: nil, updatedBy: nil,
      createdAt: "2025-01-01T00:00:00Z", updatedAt: "2025-01-01T00:00:00Z")
    let viewModel = SchoolDetailViewModel(
      schoolId: "s1", schoolsService: schools, authManager: mockAuth, familyManager: family,
      collegeService: MockCollegeScorecardService(), coachesService: MockCoachesService(),
      preferenceService: preferences, cache: MissingCache(),
      makeContactWindowService: { ContactWindowServiceImpl(fetch: { [] }) })
    let window = host(NavigationStack { SchoolDetailView(schoolId: "s1", viewModel: viewModel) }.environment(family))
    window.frame = CGRect(x: 0, y: 0, width: width, height: 3000)
    return window
  }
}
