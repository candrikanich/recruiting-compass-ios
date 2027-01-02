#if DEBUG
import SwiftUI

/// Debug-only launch target (`--offers-gallery`): the real offers screen over made-up data, so UI tests log an offer
/// without a backend or a sign-in. It starts with no offers; `--offers-gallery-logged` starts with one.
/// `--offers-gallery-save-fails` refuses every save, and the reload after that takes a while and brings back an offer
/// logged elsewhere. `--offers-gallery-read-only` is a lapsed family. Compiled out of Release.
struct OffersGalleryApp: App {
  @State private var store: EntitlementStore
  @State private var viewModel: OffersListViewModel
  private let auth = AuthManager.shared

  init() {
    let arguments = ProcessInfo.processInfo.arguments
    auth.user = User(
      id: "u1", email: "demo@example.com", emailConfirmedAt: nil, createdAt: "", updatedAt: "", role: .parent)
    let family = FamilyManager(authManager: auth)
    family.currentMember = FamilyMember(id: "u1", userId: "u1", familyUnitId: "f1", role: "parent", addedAt: nil, user: nil)
    _viewModel = State(initialValue: OffersListViewModel(
      offersService: GalleryOffersService(arguments: arguments), familyManager: family, authManager: auth,
      cache: NoOffersCache()))
    _store = State(initialValue: EntitlementStore(
      service: GalleryOfferPlanService(status: arguments.contains("--offers-gallery-read-only") ? .readOnly : .active)))
  }

  var body: some Scene {
    WindowGroup {
      NavigationStack {
        VStack(spacing: 0) {
          ReadOnlyBanner()
          OffersListView(viewModel: viewModel)
        }
      }
      .environment(store)
      .environment(auth)
      .task { await store.load(familyUnitId: "f1") }
    }
  }
}

private actor GalleryOffersService: OffersManaging {
  private struct RefusedError: Error {}
  private var offers: [Offer]
  private let refusesSaves: Bool
  private var hasRefused = false

  init(arguments: [String]) {
    offers = arguments.contains("--offers-gallery-logged") ? [Self.offer(id: "logged", percentage: 25)] : []
    refusesSaves = arguments.contains("--offers-gallery-save-fails")
  }

  private static func offer(id: String, percentage: Int?) -> Offer {
    Offer(
      id: id, userId: "u1", schoolId: "s1", offerType: .scholarship, scholarshipAmount: nil,
      scholarshipPercentage: percentage, offerDate: "2026-12-01", deadlineDate: nil, status: .pending, conditions: nil,
      notes: nil, createdAt: "2026-12-01T10:00:00Z", updatedAt: "2026-12-01T10:00:00Z")
  }

  func fetchOffers(userId: String) async throws -> [Offer] {
    guard hasRefused else { return offers }
    try await Task.sleep(for: .seconds(12))
    return [Self.offer(id: "elsewhere", percentage: 75)]
  }

  func createOffer(_ request: OfferCreateRequest) async throws -> Offer {
    if refusesSaves {
      hasRefused = true
      throw RefusedError()
    }
    let saved = Self.offer(id: "saved", percentage: request.scholarshipPercentage)
    offers.insert(saved, at: 0)
    return saved
  }

  func fetchSchools(familyUnitId: String) async throws -> [School] {
    [School(
      id: "s1", userId: "u1", name: "State University", location: nil, city: nil, state: nil, division: nil,
      conference: nil, ranking: nil, isFavorite: false, website: nil, faviconUrl: nil, twitterHandle: nil,
      instagramHandle: nil, ncaaId: nil, status: "interested", statusChangedAt: nil, notes: nil, pros: [], cons: [],
      offerDetails: nil, academicInfo: nil, amenities: nil, coachingPhilosophy: nil, coachingStyle: nil,
      recruitingApproach: nil, communicationStyle: nil, successMetrics: nil, familyUnitId: "f1", createdBy: nil,
      updatedBy: nil, createdAt: "2026-12-01T10:00:00Z", updatedAt: "2026-12-01T10:00:00Z")]
  }

  func fetchOffers(familyUnitId: String) async throws -> [Offer] { offers }
  func fetchOffer(id: String) async throws -> Offer { throw RefusedError() }
  func fetchSchool(id: String) async throws -> School { throw RefusedError() }
  func updateOffer(id: String, data: OfferUpdateRequest) async throws -> Offer { throw RefusedError() }
  func deleteOffer(id: String) async throws { throw RefusedError() }
}

/// Never holds anything, so a reload always asks the service again.
private struct NoOffersCache: CacheManaging {
  func get<T: Decodable & Sendable>(_ type: T.Type, forKey key: String) async -> T? { nil }
  func set<T: Encodable & Sendable>(_ value: T, forKey key: String, ttlSeconds: TimeInterval) async {}
  func remove(forKey key: String) async {}
  func removeAll() async {}
}

private actor GalleryOfferPlanService: EntitlementManaging {
  private let status: SubscriptionStatus

  init(status: SubscriptionStatus) {
    self.status = status
  }

  func fetchSubscription(familyUnitId: String) async throws -> FamilySubscription? {
    FamilySubscription(
      familyUnitId: familyUnitId, status: status, source: "gallery", trialEndsAt: nil, currentPeriodEnd: nil)
  }

  func fetchCanWrite(familyUnitId: String) async throws -> Bool { status != .readOnly }
  func fetchTrialCountdownVisible() async throws -> Bool { false }
}
#endif
