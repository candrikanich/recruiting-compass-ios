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
    let gate = makeGate()
    familyService.getMembershipsGate = { await gate.wait() }
    try activate("Try again", in: window)
    let isReading = await gate.untilEntered()
    XCTAssertTrue(isReading)
    let during = await reachable(in: window) { $0.contains("Loading athlete details") }
    XCTAssertTrue(during.contains("Loading athlete details"), "\(during)")
    XCTAssertFalse(during.contains("Try again"), "\(during)")
    gate.open()

    let labels = await reachable(in: window) { $0.contains(self.disclaimer) }
    XCTAssertTrue(labels.contains(disclaimer), "\(labels)")
    XCTAssertTrue(preferences.fetchedUserIds.contains(ParentViewingAthleteFixture.athleteUserId))
    XCTAssertFalse(preferences.fetchedUserIds.contains(ParentViewingAthleteFixture.parentUserId))
  }

  // MARK: - Missing sport

  private let missingSport = "We need the athlete's sport to show this school's recruiting period."

  func test_updateAthleteDetails_opensTheEditor_andClosingItReadsTheAthleteAgain() async throws {
    let preferences = MockPreferenceService()
    preferences.stubbedPlayerDetails = PlayerDetails.default
    let window = await openAthleteDetails(preferences)
    defer { window.isHidden = true }
    var saved = PlayerDetails.default
    saved.primarySport = "Baseball"
    saved.gender = "male"
    preferences.stubbedPlayerDetails = saved

    try closeAthleteDetails(in: window)

    let labels = await reachable(in: window) { !$0.contains(self.missingSport) && $0.contains(self.disclaimer) }
    XCTAssertFalse(labels.contains(missingSport), "\(labels)")
    XCTAssertTrue(labels.contains(disclaimer), "\(labels)")
  }

  func test_aFailedReadAfterTheEditorCloses_saysSo_ratherThanThatTheSportIsMissing() async throws {
    let preferences = MockPreferenceService()
    preferences.stubbedPlayerDetails = PlayerDetails.default
    let window = await openAthleteDetails(preferences)
    defer { window.isHidden = true }
    preferences.errorToThrow = URLError(.notConnectedToInternet)

    try closeAthleteDetails(in: window)

    let labels = await reachable(in: window) { $0.contains(self.failure) }
    XCTAssertTrue(labels.contains(failure), "\(labels)")
    XCTAssertTrue(labels.contains("Try again"), "\(labels)")
    XCTAssertFalse(labels.contains(missingSport), "\(labels)")
  }

  func test_pullToRefresh_readsTheAthleteAgain() async throws {
    let preferences = MockPreferenceService()
    preferences.stubbedPlayerDetails = PlayerDetails.default
    let window = hostSchool(preferences: preferences, width: 390, division: "D1")
    defer { window.isHidden = true }
    _ = await reachable(in: window) { $0.contains(self.missingSport) }
    var saved = PlayerDetails.default
    saved.primarySport = "Baseball"
    saved.gender = "male"
    preferences.stubbedPlayerDetails = saved

    let refresh = try XCTUnwrap(refreshControl(in: window), "no pull to refresh")
    refresh.sendActions(for: .valueChanged)

    let labels = await reachable(in: window) { !$0.contains(self.missingSport) }
    XCTAssertFalse(labels.contains(missingSport), "\(labels)")
  }

  private func openAthleteDetails(_ preferences: MockPreferenceService) async -> UIWindow {
    let window = hostSchool(preferences: preferences, width: 390, division: "D1")
    let labels = await reachable(in: window) { $0.contains("Update athlete details") }
    XCTAssertTrue(labels.contains(missingSport), "\(labels)")
    try? activate("Update athlete details", in: window)
    for _ in 0..<60 where window.rootViewController?.presentedViewController == nil {
      try? await Task.sleep(for: .milliseconds(50))
    }
    // Let the presentation finish, or the dismiss below is ignored.
    try? await Task.sleep(for: .seconds(1))
    return window
  }

  private func closeAthleteDetails(in window: UIWindow) throws {
    let sheet = try XCTUnwrap(window.rootViewController?.presentedViewController, "the editor never opened")
    let close = VoiceOverProbe.focusableElements(in: sheet.view).first { $0.accessibilityLabel == "Close details" }
    XCTAssertTrue(try XCTUnwrap(close, "not the editor's sheet").accessibilityActivate())
  }

  private func activate(_ label: String, in window: UIWindow) throws {
    let element = VoiceOverProbe.focusableElements(in: window).first { $0.accessibilityLabel == label }
    XCTAssertTrue(try XCTUnwrap(element, "no \(label)").accessibilityActivate(), label)
  }

  private func refreshControl(in view: UIView) -> UIRefreshControl? {
    if let scroll = view as? UIScrollView, let control = scroll.refreshControl { return control }
    return view.subviews.lazy.compactMap { self.refreshControl(in: $0) }.first
  }

  private func hostSchool(
    preferences: MockPreferenceService, width: Double, family screenFamily: FamilyManager? = nil,
    division: String = "D3"
  ) -> UIWindow {
    let family = screenFamily ?? self.family
    let schools = MockSchoolsService()
    schools.stubbedSchool = School(
      id: "s1", userId: "user-1", name: "Example State University", location: "City, ST", city: "City", state: "ST",
      division: division, conference: nil, ranking: nil, isFavorite: false, website: nil,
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
    let window = host(NavigationStack {
      SchoolDetailView(schoolId: "s1", viewModel: viewModel, athleteDetailsStub: AnyView(ClosingSheet()))
    }.environment(family))
    window.frame = CGRect(x: 0, y: 0, width: width, height: 3000)
    return window
  }
}

private struct ClosingSheet: View {
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    Button("Close details") { dismiss() }
  }
}
