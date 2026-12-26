#if DEBUG
import SwiftUI

/// Debug-only launch target (`--read-only-gallery`): the real banner, notice and forms over a made-up plan, so UI tests
/// exercise a lapsed family without a backend or a sign-in. Optional `--read-only-as-player`,
/// `--read-only-ends-later` (active until the plan is next re-read) and `--read-only-renewed` (the reverse).
/// Compiled out of Release.
struct ReadOnlyGalleryApp: App {
  @State private var store: EntitlementStore
  @State private var path = NavigationPath()
  private let auth = AuthManager.shared

  init() {
    let arguments = ProcessInfo.processInfo.arguments
    auth.user = User(
      id: "u1", email: "demo@example.com", emailConfirmedAt: nil, createdAt: "", updatedAt: "",
      role: arguments.contains("--read-only-as-player") ? .player : .parent)
    _store = State(initialValue: EntitlementStore(service: GalleryPlanService(arguments: arguments)))
  }

  var body: some Scene {
    WindowGroup {
      NavigationStack(path: $path) {
        VStack(spacing: 0) {
          ReadOnlyBanner()
          List {
            Button("Add a school") { path.append("school") }
            Button("Video links") { path.append("videos") }
          }
        }
        .navigationTitle("Read-only plan")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: String.self) { screen in
          if screen == "school" {
            AddSchoolView(
              schoolsService: SchoolsServiceImpl(supabaseManager: .shared), familyUnitId: "f1", userId: "u1",
              onSaved: { _ in path.removeLast() })
          } else {
            VideoLinksEditorView(
              athleteUserId: "u1", familyUnitId: "f1", isReadOnly: false, service: GalleryVideoLinksService())
          }
        }
      }
      .environment(store)
      .environment(auth)
      .task { await store.load(familyUnitId: "f1") }
    }
  }
}

private actor GalleryPlanService: EntitlementManaging {
  private var statuses: [SubscriptionStatus]

  init(arguments: [String]) {
    if arguments.contains("--read-only-ends-later") {
      statuses = [.active, .readOnly]
    } else if arguments.contains("--read-only-renewed") {
      statuses = [.readOnly, .active]
    } else {
      statuses = [.readOnly]
    }
  }

  func fetchSubscription(familyUnitId: String) async throws -> FamilySubscription? {
    let current = statuses.count > 1 ? statuses.removeFirst() : statuses[0]
    return FamilySubscription(
      familyUnitId: familyUnitId, status: current, source: "gallery", trialEndsAt: nil, currentPeriodEnd: nil)
  }

  func fetchCanWrite(familyUnitId: String) async throws -> Bool { true }
  func fetchTrialCountdownVisible() async throws -> Bool { true }
}

/// Refuses every change the way the server does for a lapsed family: no error, and nothing changed.
private struct GalleryVideoLinksService: VideoLinksManaging {
  func fetchVideoLinks(userId: String) async throws -> [VideoLink] {
    [VideoLink(
      id: "v1", userId: userId, familyUnitId: "f1", platform: .hudl, url: "https://hudl.com/demo", title: "Fall film",
      position: 0, healthStatus: .unknown, lastHealthCheck: nil, createdAt: nil, updatedAt: nil)]
  }
  func hasVideoLink(userId: String) async throws -> Bool { true }
  func createVideoLink(_ request: VideoLinkCreateRequest) async throws -> VideoLink { throw NothingChangedError() }
  func updateVideoLink(id: String, userId: String, _ request: VideoLinkUpdateRequest) async throws -> VideoLink {
    throw NothingChangedError()
  }
  func deleteVideoLink(id: String, userId: String) async throws { throw NothingChangedError() }
}
#endif
