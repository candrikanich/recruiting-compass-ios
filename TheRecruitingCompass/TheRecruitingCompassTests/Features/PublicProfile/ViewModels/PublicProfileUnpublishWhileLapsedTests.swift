import XCTest
@testable import TheRecruitingCompass

/// ios#821 (twin of web#2214): a read-only family can always unpublish, and nothing else becomes writable.
@MainActor
final class PublicProfileUnpublishWhileLapsedTests: XCTestCase {
    nonisolated deinit {}

    private func makeProfile(published: Bool) -> PlayerProfile {
        PlayerProfile(
            id: "p1", userId: "u1", familyUnitId: "f1", hashSlug: "ab12cd",
            isPublished: published, bio: "hi", headerColor: "blue", createdAt: "", updatedAt: ""
        )
    }

    private func loadedVM(
        _ mock: MockPublicProfileManaging, published: Bool = true, readOnly: Bool, target: String? = nil
    ) async -> PublicProfileViewModel {
        mock.stubProfile = makeProfile(published: published)
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager(), targetUserId: target)
        await vm.load()
        vm.isReadOnly = readOnly
        return vm
    }

    private func jsonKeys(_ payload: UpdateProfilePayload) throws -> Set<String> {
        let data = try JSONEncoder().encode(payload)
        return Set(try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any]).keys)
    }

    func testLapsedUnpublishSendsOnlyIsPublishedFalse() async throws {
        let mock = MockPublicProfileManaging()
        let vm = await loadedVM(mock, readOnly: true)
        vm.isPublished = false
        await vm.setPublished(false)
        let payload = try XCTUnwrap(mock.attemptedPayloads.last)
        XCTAssertEqual(try jsonKeys(payload), ["is_published"])
        XCTAssertEqual(payload.isPublished, false)
        XCTAssertFalse(vm.isPublished)
        XCTAssertNil(vm.publishError)
    }

    func testLapsedUnpublishForParentCarriesOnlyTheAthleteId() async throws {
        let mock = MockPublicProfileManaging()
        let vm = await loadedVM(mock, readOnly: true, target: "athlete-A")
        vm.isPublished = false
        await vm.setPublished(false)
        let payload = try XCTUnwrap(mock.attemptedPayloads.last)
        XCTAssertEqual(try jsonKeys(payload), ["is_published", "athleteId"])
    }

    func testFailedUnpublishSnapsBackToPublishedWithRetryCopy() async {
        let mock = MockPublicProfileManaging()
        let vm = await loadedVM(mock, readOnly: true)
        mock.errorToThrow = PublicProfileAPIError.server(500)
        vm.isPublished = false
        await vm.setPublished(false)
        XCTAssertTrue(vm.isPublished, "the toggle must not show off when the request failed")
        XCTAssertEqual(vm.publishError, "Couldn't unpublish your profile. Try again.")
        XCTAssertTrue(vm.profile?.isPublished == true)
    }

    func testForbiddenUnpublishAlsoSnapsBack() async {
        let mock = MockPublicProfileManaging()
        let vm = await loadedVM(mock, readOnly: true)
        mock.errorToThrow = PublicProfileAPIError.serverMessage("Subscription required")
        vm.isPublished = false
        await vm.setPublished(false)
        XCTAssertTrue(vm.isPublished)
        XCTAssertEqual(vm.publishError, "Couldn't unpublish your profile. Try again.")
    }

    func testRetryAfterFailureSucceedsAndClearsError() async {
        let mock = MockPublicProfileManaging()
        let vm = await loadedVM(mock, readOnly: true)
        mock.errorToThrow = PublicProfileAPIError.server(500)
        vm.isPublished = false
        await vm.setPublished(false)
        mock.errorToThrow = nil
        vm.isPublished = false
        await vm.setPublished(false)
        XCTAssertFalse(vm.isPublished)
        XCTAssertNil(vm.publishError)
        XCTAssertEqual(mock.attemptedPayloads.count, 2)
    }

    func testSnapBackDoesNotTriggerAnotherRequest() async {
        let mock = MockPublicProfileManaging()
        let vm = await loadedVM(mock, readOnly: true)
        mock.errorToThrow = PublicProfileAPIError.server(500)
        vm.isPublished = false
        await vm.setPublished(false)
        let before = mock.attemptedPayloads.count
        await vm.setPublished(true)
        XCTAssertEqual(mock.attemptedPayloads.count, before, "the snap-back echo must not send a request")
    }

    func testSnapBackAfterFailedUnpublishOnWritableFamilyDoesNotSendASecondSave() async {
        let mock = MockPublicProfileManaging()
        let vm = await loadedVM(mock, readOnly: false)
        mock.errorToThrow = PublicProfileAPIError.server(500)
        vm.isPublished = false
        await vm.setPublished(false)
        XCTAssertTrue(vm.isPublished)
        let attempts = mock.attemptedPayloads.count
        await vm.setPublished(true)
        XCTAssertEqual(mock.attemptedPayloads.count, attempts, "the snap-back echo must not republish with a save")
    }

    func testPublishedChangeIsMarkedInFlightWhileTheRequestRuns() async {
        let mock = MockPublicProfileManaging()
        let vm = await loadedVM(mock, readOnly: false)
        var duringRequest: [Bool] = []
        mock.onUpdateProfile = { duringRequest.append(vm.isUpdatingPublish) }
        XCTAssertFalse(vm.isUpdatingPublish)
        vm.isPublished = false
        await vm.setPublished(false)
        XCTAssertEqual(duringRequest, [true], "the toggle must be disabled while the request runs")
        XCTAssertFalse(vm.isUpdatingPublish, "and enabled again once it answers")
    }

    func testPublishInFlightIsAlsoMarkedAndCleared() async {
        let mock = MockPublicProfileManaging()
        let vm = await loadedVM(mock, published: false, readOnly: false)
        var duringRequest: [Bool] = []
        mock.onUpdateProfile = { duringRequest.append(vm.isUpdatingPublish) }
        vm.isPublished = true
        await vm.setPublished(true)
        XCTAssertEqual(duringRequest, [true])
        XCTAssertFalse(vm.isUpdatingPublish)
    }

    func testLapsedPublishIsRefusedWithoutARequest() async {
        let mock = MockPublicProfileManaging()
        let vm = await loadedVM(mock, published: false, readOnly: true)
        vm.isPublished = true
        await vm.setPublished(true)
        XCTAssertTrue(mock.attemptedPayloads.isEmpty)
        XCTAssertFalse(vm.isPublished, "a lapsed family cannot publish")
    }

    func testLapsedSaveSendsNothingSoNoOtherFieldIsWritable() async {
        let mock = MockPublicProfileManaging()
        let vm = await loadedVM(mock, readOnly: true)
        vm.bio = "changed"
        vm.vanitySlug = "new-slug"
        await vm.save()
        XCTAssertTrue(mock.attemptedPayloads.isEmpty)
    }

    func testWritableFamilyStillSavesEverythingOnPublish() async {
        let mock = MockPublicProfileManaging()
        let vm = await loadedVM(mock, published: false, readOnly: false)
        vm.isPublished = true
        await vm.setPublished(true)
        XCTAssertEqual(mock.updatedPayloads.last?.isPublished, true)
        XCTAssertEqual(mock.updatedPayloads.last?.bio, "hi")
        XCTAssertTrue(vm.isPublished)
    }

    func testWritableUnpublishUsesTheSameUnpublishOnlyRequest() async throws {
        let mock = MockPublicProfileManaging()
        let vm = await loadedVM(mock, readOnly: false)
        vm.isPublished = false
        await vm.setPublished(false)
        XCTAssertEqual(try jsonKeys(try XCTUnwrap(mock.attemptedPayloads.last)), ["is_published"])
    }

    func testLapsedNoticeNamesNoWebPurchasePath() {
        let words = [PublicProfileViewModel.lapsedNotice, PublicProfileViewModel.unpublishFailedMessage]
        for text in words {
            for banned in ["website", "web ", "stripe", "link", "checkout", "browser"] {
                XCTAssertFalse(text.lowercased().contains(banned), "\(text) mentions \(banned)")
            }
        }
    }
}
