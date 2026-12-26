import Foundation
@testable import TheRecruitingCompass

/// `PreferenceManaging` mock. Stub `.player` and `.dashboard`; other categories return nil.
final class MockPreferenceService: PreferenceManaging, @unchecked Sendable {
    var stubbedPlayerDetails: PlayerDetails?
    var stubbedDashboardVisibility: DashboardWidgetVisibility?
    var stubbedHomeLocation: HomeLocation?
    var errorToThrow: Error?
    /// Fails one category's fetch while the others succeed.
    var errorsByCategory: [PreferenceCategory: Error] = [:]
    var saveErrorsByCategory: [PreferenceCategory: Error] = [:]
    /// Runs after each fetch and save, so a test can change the signed-in account between two of them.
    var onFetch: ((PreferenceCategory) -> Void)?
    var onSave: ((PreferenceCategory) -> Void)?
    private(set) var savedCategories: [PreferenceCategory] = []
    /// Fetches run concurrently (visibility, player details and location load in parallel), so the log is locked.
    private let fetchedUserIdsLock = NSLock()
    private var _fetchedUserIds: [String?] = []
    var fetchedUserIds: [String?] { fetchedUserIdsLock.withLock { _fetchedUserIds } }
    private(set) var savedUserIds: [String?] = []
    private(set) var savedPlayerDetails: PlayerDetails?
    private(set) var savedHomeLocation: HomeLocation?
    private(set) var saveCallCount = 0

    func fetchPreferences<T: Codable>(category: PreferenceCategory, userId: String?) async throws -> T? {
        if let error = errorsByCategory[category] ?? errorToThrow { throw error }
        fetchedUserIdsLock.withLock { _fetchedUserIds.append(userId) }
        defer { onFetch?(category) }
        switch category {
        case .player:
            return stubbedPlayerDetails as? T
        case .dashboard:
            return stubbedDashboardVisibility as? T
        case .location:
            return stubbedHomeLocation as? T
        default:
            return nil
        }
    }

    func savePreferences<T: Codable>(category: PreferenceCategory, userId: String?, data: T) async throws -> T {
        if let error = saveErrorsByCategory[category] ?? errorToThrow { throw error }
        defer { onSave?(category) }
        saveCallCount += 1
        savedCategories.append(category)
        savedUserIds.append(userId)
        if let playerDetails = data as? PlayerDetails {
            savedPlayerDetails = playerDetails
        }
        if let homeLocation = data as? HomeLocation {
            savedHomeLocation = homeLocation
        }
        return data
    }

    func deletePreferences(category: PreferenceCategory) async throws {
        if let errorToThrow { throw errorToThrow }
    }
}
