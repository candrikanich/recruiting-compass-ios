import XCTest
@testable import TheRecruitingCompass

/// Shared items live only on this device, so nothing on the server deletes them with the account.
@MainActor
final class ProfileAccountDeletionSharedItemsTests: XCTestCase {
  private let mockProfileService = MockProfileService()

  nonisolated deinit {}

  /// Shares one item, runs `steps` on the profile, then signs out `days` later, as the app root would once the account is gone.
  private func itemsLeft(signedOutAfter days: Double, _ steps: (ProfileViewModel) async -> Void) async throws -> Int {
    let directory = FileManager.default.temporaryDirectory.appending(path: "ProfileViewModelTests-\(UUID().uuidString)")
    addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
    let store = SharedItemStore(directory: directory)
    store.setOwner("user-a")
    try store.add(kind: .event, title: "Camp")
    await steps(ProfileViewModel(
      profileService: mockProfileService, photoService: MockProfilePhotoService(),
      sharedItems: SharedItemsInbox(store: store, isShipped: true)))
    store.setOwner(nil, now: .now.addingTimeInterval(days * 24 * 60 * 60))
    return try FileManager.default.contentsOfDirectory(atPath: directory.appending(path: "SharedItems").path).count
  }

  func testConfirmDeletion_sharedItemsGoWithTheAccount_notBefore() async throws {
    let before = try await itemsLeft(signedOutAfter: 29) { await $0.confirmDeletion() }
    let after = try await itemsLeft(signedOutAfter: 31) { await $0.confirmDeletion() }
    XCTAssertEqual(before, 1)
    XCTAssertEqual(after, 0)
  }

  func testConfirmDeletion_failure_keepsSharedItems() async throws {
    mockProfileService.shouldThrowOnRequestDeletion = true
    let left = try await itemsLeft(signedOutAfter: 31) { await $0.confirmDeletion() }
    XCTAssertEqual(left, 1)
  }

  func testCancelDeletionRequest_keepsSharedItems() async throws {
    let left = try await itemsLeft(signedOutAfter: 31) {
      await $0.confirmDeletion()
      await $0.cancelDeletionRequest()
    }
    XCTAssertEqual(left, 1)
  }

  func testCancelDeletionRequest_failure_stillDeletesSharedItems() async throws {
    mockProfileService.shouldThrowOnCancelDeletion = true
    let left = try await itemsLeft(signedOutAfter: 31) {
      await $0.confirmDeletion()
      await $0.cancelDeletionRequest()
    }
    XCTAssertEqual(left, 0)
  }

  func testLoadDeletionStatus_requestedOnAnotherDevice_deletesSharedItems() async throws {
    mockProfileService.stubbedDeletionRequestedAt = .now.addingTimeInterval(-10 * 24 * 60 * 60)
    let left = try await itemsLeft(signedOutAfter: 21) { await $0.loadDeletionStatus() }
    XCTAssertEqual(left, 0)
  }

  func testLoadDeletionStatus_canceledOnAnotherDevice_keepsSharedItems() async throws {
    let left = try await itemsLeft(signedOutAfter: 31) {
      await $0.confirmDeletion()
      await $0.loadDeletionStatus()
    }
    XCTAssertEqual(left, 1)
  }

  func testLoadDeletionStatus_failure_isNotTakenForACancellation() async throws {
    mockProfileService.shouldThrowOnGetDeletionStatus = true
    let left = try await itemsLeft(signedOutAfter: 31) {
      await $0.confirmDeletion()
      await $0.loadDeletionStatus()
    }
    XCTAssertEqual(left, 0)
  }
}
