import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// Renders the real `CoachDetailView` (services mocked) so a regression that stops it loading Send Profile state
/// for its own coach - modifier removed, commented out, in a branch that never renders, or ignoring the coach
/// id - fails here rather than only in a manual pass.
@MainActor
final class CoachDetailSendProfileRenderTests: SkeletonScreenTestCase {
    nonisolated deinit {}

    private func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<100 where !condition() {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    private let service = MockPublicProfileManaging()
    private let realtime = MockCoachDetailRealtimeService()
    private let coach = Coach(
        id: "coach-render-1", firstName: "Jane", lastName: "Smith", email: "c@x.edu", phone: nil,
        schoolId: "s1", createdAt: "", updatedAt: ""
    )

    private func screen() -> some View {
        let auth = MockAuthManager()
        auth.setMockUser(User(
            id: "u1", email: "o@x.com", emailConfirmedAt: nil, fullName: "Sam Carter",
            createdAt: "", updatedAt: "", role: nil, dateOfBirth: nil
        ))
        service.stubProfile = PlayerProfile(
            id: "p1", userId: "u1", familyUnitId: "f1", hashSlug: "ab", vanitySlug: "sam", isPublished: true,
            bio: nil, headerColor: "slate", showAcademics: true, showAthletic: true, showFilm: true,
            showSchools: true, createdAt: "", updatedAt: ""
        )
        let sendVM = SendProfileViewModel(
            service: service, authManager: auth, preferenceService: MockPreferenceService(),
            photoService: MockProfilePhotoService(), interactionsService: MockInteractionsService(),
            familyManager: FamilyManager(familyService: MockFamilyService(), authManager: auth)
        )
        let detailVM = CoachDetailViewModel(
            coachId: coach.id, allCoaches: [coach], allSchools: [],
            coachesService: MockCoachesService(), interactionsService: MockInteractionsService(),
            authManager: auth, cache: InMemoryCache()
        )
        return NavigationStack { [realtime] in
            CoachDetailView(
                coachId: coach.id, allCoaches: [coach], viewModel: detailVM, sendProfileViewModel: sendVM,
                makeRealtimeService: { realtime }
            )
        }
    }

    func testRenderedCoachScreenLoadsSendProfileStateForItsOwnCoach() async {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = UIHostingController(rootView: screen())
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        await waitUntil { !service.fetchedTrackingCoachIds.isEmpty && !realtime.subscribedCoachIds.isEmpty }

        XCTAssertEqual(service.fetchedTrackingCoachIds, [coach.id])
        // The screen's realtime subscription goes through the injected mock, never a live channel.
        XCTAssertEqual(realtime.subscribedCoachIds, [coach.id])
    }

    func testSendProfileWarnsAParentButNotAnAthlete() async {
        let athlete = FamilyManager(familyService: MockFamilyService(), authManager: mockAuth)
        for (viewer, isWarned) in [(family, true), (athlete, false)] {
            let window = host(screen().environment(viewer))
            defer { window.isHidden = true }
            window.frame.size.height = 3000
            let labels = await reachable(in: window) { $0.contains("Send Profile") }
            XCTAssertTrue(labels.contains("Send Profile"), "\(labels)")
            XCTAssertEqual(
                labels.contains { $0.contains("This message should come from your athlete.") }, isWarned, "\(labels)")
        }
    }
}
