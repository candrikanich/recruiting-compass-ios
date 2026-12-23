#if DEBUG
import SwiftUI

/// Debug-only launch target (`--shared-items-gallery`): the real shared items list and sign-out button over a temporary
/// folder seeded with three items, so UI tests reach them without the share extension, a backend or a sign-in.
/// Reviewing saves to stand-ins for a parent of one athlete. `--shared-items-slow-save` holds each save for a few seconds,
/// and `--shared-items-empty` seeds nothing. `--shared-items-arriving` also seeds nothing and swaps the list for a button
/// that saves an item without telling the app, as sharing from Safari in Split View does. Compiled out of Release.
struct SharedItemsGalleryApp: App {
  private let store: SharedItemStore
  @State private var inbox: SharedItemsInbox
  @State private var userId: String? = SharedItemsGallery.userId

  init() {
    let store = SharedItemsGallery.store(arguments: ProcessInfo.processInfo.arguments)
    let inbox = SharedItemsInbox(store: store, isShipped: true)
    inbox.reload()
    self.store = store
    _inbox = State(initialValue: inbox)
  }

  var body: some Scene {
    WindowGroup {
      NavigationStack {
        content.safeAreaInset(edge: .bottom) { accountBar }
      }
      .tracksSharedItemsOwner(userId: userId, isCheckingSession: false, inbox: inbox, reset: inbox.deleteAll)
    }
  }

  @ViewBuilder private var content: some View {
    if ProcessInfo.processInfo.arguments.contains("--shared-items-arriving") {
      Button("Share from another app") { SharedItemsGallery.seedVideo(store) }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      SharedItemsView(inbox: inbox, makeReview: SharedItemsGallery.review)
    }
  }

  @ViewBuilder private var accountBar: some View {
    HStack {
      Text(userId == nil ? "Signed out" : "Signed in")
        .accessibilityIdentifier("gallery-account")
      Spacer()
      if userId == nil {
        Button("Sign in") { userId = SharedItemsGallery.userId }
      } else {
        SignOutButton(inbox: inbox, action: { userId = nil }, label: { Text("Sign out") })
          .accessibilityIdentifier("gallery-sign-out")
      }
    }
    .padding()
    .background(.bar)
  }
}

@MainActor
private enum SharedItemsGallery {
  static let userId = "gallery-user"

  static func store(arguments: [String]) -> SharedItemStore {
    let store = SharedItemStore(
      directory: FileManager.default.temporaryDirectory.appending(path: "SharedItemsGallery-\(UUID().uuidString)"))
    store.setOwner(userId)
    if arguments.allSatisfy({ !["--shared-items-empty", "--shared-items-arriving"].contains($0) }) { seed(store) }
    return store
  }

  static func seedVideo(_ store: SharedItemStore) {
    do {
      try store.add(kind: .video, title: "Fall highlights", url: URL(string: "https://youtu.be/example"))
    } catch {
      fatalError("Couldn't share into the gallery: \(error)")
    }
  }

  static func review(_ item: SharedItem, _ inbox: SharedItemsInbox) -> SharedItemReviewViewModel {
    let auth = AuthManager.shared
    auth.user = User(
      id: userId, email: "parent@example.com", emailConfirmedAt: nil, createdAt: "", updatedAt: "", role: .parent)
    let family = FamilyManager(authManager: auth)
    family.currentMember = member(userId, role: "parent", name: "Jordan Lee")
    family.familyMembers = [member("gallery-athlete", role: "player", name: "Maya Lee")]
    let delay: Duration = ProcessInfo.processInfo.arguments.contains("--shared-items-slow-save") ? .seconds(8) : .zero
    return SharedItemReviewViewModel(
      item: item, inbox: inbox, familyManager: family, authManager: auth,
      videoLinksService: GalleryVideoLinksService(delay: delay), documentsService: GalleryDocumentsService(delay: delay))
  }

  private static func member(_ id: String, role: String, name: String) -> FamilyMember {
    FamilyMember(
      id: id, userId: id, familyUnitId: "gallery-family", role: role, addedAt: nil,
      user: FamilyMemberUser(id: id, email: "\(id)@example.com", fullName: name, role: role))
  }

  private static func seed(_ store: SharedItemStore) {
    do {
      try store.add(kind: .event, title: "Winter Prospect Camp", url: URL(string: "https://register.example.com/camp"))
      try store.add(kind: .video, title: "Fall highlights", url: URL(string: "https://youtu.be/example"))
      let pdf = FileManager.default.temporaryDirectory.appending(path: "transcript.pdf")
      try Data("%PDF".utf8).write(to: pdf)
      try store.add(kind: .document, title: "Transcript", file: pdf)
    } catch {
      fatalError("Couldn't seed the shared items gallery: \(error)")
    }
  }
}

private struct NotInGalleryError: Error {}

private struct GalleryVideoLinksService: VideoLinksManaging {
  let delay: Duration

  func fetchVideoLinks(userId: String) async throws -> [VideoLink] { [] }
  func hasVideoLink(userId: String) async throws -> Bool { false }
  func createVideoLink(_ request: VideoLinkCreateRequest) async throws -> VideoLink {
    try await Task.sleep(for: delay)
    return VideoLink(
      id: UUID().uuidString, userId: request.userId, familyUnitId: request.familyUnitId, platform: request.platform,
      url: request.url, title: request.title, position: request.position, healthStatus: .unknown, lastHealthCheck: nil,
      createdAt: nil, updatedAt: nil)
  }
  func updateVideoLink(id: String, userId: String, _ request: VideoLinkUpdateRequest) async throws -> VideoLink {
    throw NotInGalleryError()
  }
  func deleteVideoLink(id: String, userId: String) async throws { throw NotInGalleryError() }
}

private struct GalleryDocumentsService: DocumentsManaging {
  let delay: Duration

  func uploadDocument(
    userId: String, uploadedBy: String, file: Data, fileName: String, mimeType: String, type: DocumentType, title: String,
    description: String?, schoolId: String?, version: Int, familyUnitId: String?
  ) async throws -> Document {
    try await Task.sleep(for: delay)
    return Document(
      id: UUID().uuidString, userId: userId, type: type, title: title, description: description, fileUrl: fileName,
      fileType: mimeType, version: version, schoolId: schoolId, isCurrent: true, sharedWithSchools: [],
      uploadedBy: uploadedBy, createdAt: nil, updatedAt: nil, familyUnitId: familyUnitId)
  }
  func fetchDocuments(familyUnitId: String) async throws -> [Document] { [] }
  func fetchDocument(id: String) async throws -> Document { throw NotInGalleryError() }
  func updateDocument(id: String, title: String?, description: String?, schoolId: String?) async throws -> Document {
    throw NotInGalleryError()
  }
  func fetchVersionHistory(documentId: String, document: Document) async throws -> [DocumentVersion] { [] }
  func updateDocumentIsCurrent(id: String, isCurrent: Bool) async throws { throw NotInGalleryError() }
  func shareDocument(documentId: String, schoolId: String) async throws { throw NotInGalleryError() }
  func revokeShare(documentId: String, schoolId: String) async throws { throw NotInGalleryError() }
  func deleteDocument(id: String, userId: String) async throws { throw NotInGalleryError() }
}
#endif
