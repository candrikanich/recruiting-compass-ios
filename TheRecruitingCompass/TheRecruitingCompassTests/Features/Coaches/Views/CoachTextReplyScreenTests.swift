import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// "A coach texted me" on the real screens, found and tapped the way VoiceOver would.
final class CoachTextReplyScreenTests: SkeletonScreenTestCase {
  nonisolated deinit {}

  private let entryLabel = "A coach texted me"

  // MARK: - School detail

  func test_schoolDetail_offersIt_inOneColumnAndTwo() async {
    for isWide in [false, true] {
      let layout = Layout(isWide: isWide)
      let window = hostSchool(layout, coaches: [coach("c1", "Sam")])
      let labels = await reachable(in: window) { $0.contains { $0.contains(self.entryLabel) } }
      XCTAssertEqual(labels.filter { $0.contains(entryLabel) }.count, 1, "wide: \(isWide); got \(labels)")
      window.isHidden = true
    }
  }

  /// Rotating or resizing rebuilds the columns, and must not close what the athlete has open.
  func test_schoolDetail_whatItOpened_survivesALayoutChange() async throws {
    let layout = Layout(isWide: true)
    let window = hostSchool(layout, coaches: [coach("c1", "Sam"), coach("c2", "Lee")])
    defer { window.isHidden = true }
    try await tap(entryLabel, in: window)
    await waitUntil { window.rootViewController?.presentedViewController != nil }
    XCTAssertNotNil(window.rootViewController?.presentedViewController, "never asked which coach")

    layout.isWide = false
    window.layoutIfNeeded()
    try? await Task.sleep(for: .seconds(1))
    XCTAssertNotNil(window.rootViewController?.presentedViewController, "closed by the layout change")
  }

  // MARK: - The reply

  func test_theFlow_reachesCopy_atTheLargestTextSize() async throws {
    let model = makeModel()
    await model.load()
    let window = host(
      CoachTextReplyView(context: QuickCommunicationContext(coach: model.composer.coach, schoolName: "Duke"), model: model)
        .environment(\.dynamicTypeSize, .accessibility5))
    defer { window.isHidden = true }

    try await tap("They're interested", in: window)
    try await tap("Continue", in: window)
    let blocked = await reachable(in: window) { $0.contains("Add this to finish your reply.") }
    XCTAssertTrue(blocked.contains("Add this to finish your reply."), "\(blocked)")

    model.composer.authoredValues["programDetail"] = "Your team plays hard."
    try await tap("Continue", in: window)
    let preview = await reachable(in: window) { $0.contains("Copy reply") }
    XCTAssertTrue(preview.contains("Copy reply"), "\(preview)")
    XCTAssertTrue(preview.contains { $0.contains("Your team plays hard.") }, "\(preview)")
    XCTAssertTrue(preview.contains { $0.hasPrefix("Tip: ") }, "\(preview)")
    XCTAssertTrue(preview.contains { $0.contains("NCAA, NAIA or NJCAA") }, "\(preview)")
  }

  // MARK: - Helpers

  @Observable
  final class Layout {
    var isWide: Bool
    init(isWide: Bool) { self.isWide = isWide }
  }

  private struct Resizable<Content: View>: View {
    let layout: Layout
    let content: Content
    var body: some View { content.environment(\.horizontalSizeClass, layout.isWide ? .regular : .compact) }
  }

  private func hostSchool(_ layout: Layout, coaches: [Coach]) -> UIWindow {
    let schools = MockSchoolsService()
    schools.stubbedSchool = school
    let coachesService = MockCoachesService()
    coachesService.stubbedCoaches = coaches
    let viewModel = SchoolDetailViewModel(
      schoolId: "s1", schoolsService: schools, authManager: mockAuth, familyManager: family,
      collegeService: MockCollegeScorecardService(), coachesService: coachesService,
      preferenceService: MockPreferenceService(), cache: MissingCache(),
      makeContactWindowService: { ContactWindowServiceImpl(fetch: { [] }) })
    let window = host(Resizable(
      layout: layout, content: NavigationStack { SchoolDetailView(schoolId: "s1", viewModel: viewModel) }))
    // Past the 700pt that two columns need.
    window.frame = CGRect(x: 0, y: 0, width: 1000, height: 3000)
    return window
  }

  private func tap(_ label: String, in window: UIWindow) async throws {
    _ = await reachable(in: window) { $0.contains { $0.hasPrefix(label) } }
    let element = VoiceOverProbe.focusableElements(in: window).first { $0.accessibilityLabel?.hasPrefix(label) == true }
    XCTAssertTrue(try XCTUnwrap(element, "no \(label)").accessibilityActivate(), label)
    try? await Task.sleep(for: .milliseconds(700))
  }

  private func waitUntil(_ condition: () -> Bool) async {
    for _ in 0..<60 where !condition() { try? await Task.sleep(for: .milliseconds(50)) }
  }

  private func makeModel() -> CoachTextReplyViewModel {
    let templates = MockCommunicationTemplatesService()
    templates.mockTemplates = CoachTextReply.allCases.map {
      CommunicationTemplate(
        id: $0.slug, userId: "", name: $0.slug, type: .message, body: "Thanks for the text. {{programDetail}}",
        variables: nil, createdAt: "", updatedAt: "", slug: $0.slug, requiredVariables: ["programDetail"],
        isPredefined: true)
    }
    let interactions = MockInteractionsService()
    let coaches = MockCoachesService()
    let composer = QuickCommunicationViewModel(
      coach: coach("c1", "Sam"), schoolName: "Duke", templatesService: templates, interactionsService: interactions,
      coachesService: coaches, templateVariablesService: ReplyRegistry(), contextService: ReplyContext(),
      schoolsService: MockSchoolsService(), athleteMessagesService: ReplyMessages(),
      guardianService: MockGuardianService())
    let model = CoachTextReplyViewModel(composer: composer, interactionsService: interactions, coachesService: coaches)
    model.configure(
      loggedBy: "u1", familyUnitId: "f1", athleteUserId: "a1", isParent: false, accessToken: { "tok" })
    return model
  }

  private func coach(_ id: String, _ firstName: String) -> Coach {
    Coach(id: id, firstName: firstName, lastName: "Smith", email: nil, phone: "4405550134", position: "Head coach",
          schoolId: "s1", createdAt: "", updatedAt: "")
  }

  private var school: School {
    School(
      id: "s1", userId: "user-1", name: "Duke University", location: "City, ST", city: "City", state: "ST",
      division: "D1", conference: "ACC", ranking: nil, isFavorite: false, website: nil,
      faviconUrl: nil, twitterHandle: nil, instagramHandle: nil, ncaaId: nil, status: "interested",
      statusChangedAt: nil, notes: nil, pros: [], cons: [], offerDetails: nil,
      academicInfo: nil, amenities: nil, coachingPhilosophy: nil, coachingStyle: nil,
      recruitingApproach: nil, communicationStyle: nil, successMetrics: nil,
      familyUnitId: ParentViewingAthleteFixture.familyUnitId, createdBy: nil, updatedBy: nil,
      createdAt: "2025-01-01T00:00:00Z", updatedAt: "2025-01-01T00:00:00Z")
  }
}
