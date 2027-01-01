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

  /// SwiftUI cancels the pull's task when the page redraws, so a changed school is what used to lose the card's read.
  func test_pullToRefresh_readsTheAthleteAgain() async throws {
    for schoolChanges in [true, false] {
      let preferences = MockPreferenceService()
      preferences.stubbedPlayerDetails = PlayerDetails.default
      let schools = MockSchoolsService()
      let window = hostSchool(preferences: preferences, width: 390, division: "D1", schools: schools)
      defer { window.isHidden = true }
      let before = await reachable(in: window) { $0.contains(self.disclaimer) }
      XCTAssertTrue(before.contains(missingSport), "\(before)")
      preferences.stubbedPlayerDetails = baseballPlayer()
      if schoolChanges { schools.stubbedSchool = schools.stubbedSchool?.with(pros: [newPro]) }

      try pull(window)

      let labels = await reachable(in: window) {
        !$0.contains(self.missingSport) && $0.contains(self.disclaimer) && (!schoolChanges || self.showsNewPro($0))
      }
      XCTAssertEqual(schools.fetchSchoolCallCount, 2, "the pull didn't read the school")
      XCTAssertEqual(showsNewPro(labels), schoolChanges, "school changed: \(schoolChanges) \(labels)")
      XCTAssertFalse(labels.contains(missingSport), "school changed: \(schoolChanges) \(labels)")
      XCTAssertTrue(labels.contains(disclaimer), "school changed: \(schoolChanges) \(labels)")
    }
  }

  func test_pullToRefresh_afterAFailedRead_showsTheCard() async throws {
    for schoolChanges in [true, false] {
      let preferences = MockPreferenceService()
      preferences.errorToThrow = URLError(.notConnectedToInternet)
      let schools = MockSchoolsService()
      let window = hostSchool(preferences: preferences, width: 390, division: "D1", schools: schools)
      defer { window.isHidden = true }
      let before = await reachable(in: window) { $0.contains(self.failure) }
      XCTAssertTrue(before.contains(failure), "\(before)")
      preferences.errorToThrow = nil
      preferences.stubbedPlayerDetails = baseballPlayer()
      if schoolChanges { schools.stubbedSchool = schools.stubbedSchool?.with(pros: [newPro]) }

      try pull(window)

      let labels = await reachable(in: window) {
        $0.contains(self.disclaimer) && (!schoolChanges || self.showsNewPro($0))
      }
      XCTAssertEqual(schools.fetchSchoolCallCount, 2, "the pull didn't read the school")
      XCTAssertEqual(showsNewPro(labels), schoolChanges, "school changed: \(schoolChanges) \(labels)")
      XCTAssertTrue(labels.contains(disclaimer), "school changed: \(schoolChanges) \(labels)")
      XCTAssertFalse(labels.contains(failure), "school changed: \(schoolChanges) \(labels)")
    }
  }

  func test_pullToRefresh_thatFails_keepsAGoodCard_andOtherwiseOffersTryAgain() async throws {
    for startsGood in [true, false] {
      let preferences = MockPreferenceService()
      if startsGood {
        preferences.stubbedPlayerDetails = baseballPlayer()
      } else {
        preferences.errorToThrow = URLError(.notConnectedToInternet)
      }
      let schools = MockSchoolsService()
      let window = hostSchool(preferences: preferences, width: 390, division: "D1", schools: schools)
      defer { window.isHidden = true }
      let shown = startsGood ? disclaimer : failure
      let before = await reachable(in: window) { $0.contains(shown) }
      XCTAssertTrue(before.contains(shown), "\(before)")
      preferences.errorToThrow = URLError(.timedOut)
      schools.stubbedSchool = schools.stubbedSchool?.with(pros: [newPro])

      try pull(window)

      _ = await reachable(in: window) { self.showsNewPro($0) }
      try? await Task.sleep(for: .milliseconds(300))
      let labels = traverse(window)
      XCTAssertTrue(showsNewPro(labels), "the page never redrew: \(labels)")
      XCTAssertTrue(labels.contains(shown), "started good: \(startsGood) \(labels)")
      // Other sections have their own "Try again", so the card's is the one right after its message.
      XCTAssertEqual(
        labels.drop { $0 != failure }.dropFirst().first, startsGood ? nil : "Try again",
        "started good: \(startsGood) \(labels)")
      XCTAssertFalse(labels.contains("Loading athlete details"), "\(labels)")
    }
  }

  private let newPro = "New lights at the field"

  private func showsNewPro(_ labels: [String]) -> Bool {
    labels.contains { $0.contains(newPro) }
  }

  private func baseballPlayer() -> PlayerDetails {
    var details = PlayerDetails.default
    details.primarySport = "Baseball"
    details.gender = "male"
    return details
  }

  private func pull(_ window: UIWindow) throws {
    let control = try XCTUnwrap(refreshControl(in: window), "no pull to refresh")
    control.sendActions(for: .valueChanged)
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
    division: String = "D3", schools: MockSchoolsService = MockSchoolsService()
  ) -> UIWindow {
    let family = screenFamily ?? self.family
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
