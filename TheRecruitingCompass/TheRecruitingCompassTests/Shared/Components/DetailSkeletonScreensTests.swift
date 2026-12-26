import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// The pushed detail screens, rendered for real with the first fetch held: each must show its skeleton
/// (one "Loading <thing>" element, placeholder cards drawn, no spinner), not the old centred spinner.
final class DetailSkeletonScreensTests: SkeletonScreenTestCase {
  func test_coachDetail_coldLoad_showsSkeleton() async {
    let gate = makeGate()
    let viewModel = CoachDetailViewModel(
      coachId: "c1", coachesService: MockCoachesService(), interactionsService: MockInteractionsService(),
      authManager: mockAuth, cache: MissingCache(gate: gate)
    )
    let screen = NavigationStack {
      CoachDetailView(coachId: "c1", viewModel: viewModel,
                      makeRealtimeService: { MockCoachDetailRealtimeService() })
    }
    await assertColdLoadShowsSkeleton(screen, label: "Loading coach details", gate: gate)
  }

  func test_schoolDetail_coldLoad_showsSkeleton() async {
    let gate = makeGate()
    let viewModel = SchoolDetailViewModel(
      schoolId: "s1", schoolsService: MockSchoolsService(), authManager: mockAuth, familyManager: family,
      collegeService: MockCollegeScorecardService(), coachesService: MockCoachesService(), preferenceService: MockPreferenceService(),
      cache: MissingCache(gate: gate)
    )
    let screen = NavigationStack { SchoolDetailView(schoolId: "s1", viewModel: viewModel) }
    await assertColdLoadShowsSkeleton(screen, label: "Loading school details", gate: gate)
  }

  func test_interactionDetail_coldLoad_showsSkeleton() async {
    let gate = makeGate()
    let service = MockInteractionsService()
    service.fetchInteractionGate = gate
    let screen = NavigationStack {
      InteractionDetailView(interactionId: "i1", familyUnitId: "f1", interactionsService: service, authManager: mockAuth)
    }
    await assertColdLoadShowsSkeleton(screen, label: "Loading interaction details", gate: gate)
  }
}
