#if DEBUG
import SwiftUI

/// Debug-only launch target (`--shared-items-gallery`): the real shared items list and sign-out button over a temporary
/// folder seeded with three items, so UI tests reach them without the share extension, a backend or a sign-in.
/// `--shared-items-empty` seeds nothing. Compiled out of Release.
struct SharedItemsGalleryApp: App {
  @State private var inbox = SharedItemsGallery.inbox(arguments: ProcessInfo.processInfo.arguments)
  @State private var userId: String? = SharedItemsGallery.userId

  var body: some Scene {
    WindowGroup {
      NavigationStack {
        SharedItemsView(inbox: inbox)
          .safeAreaInset(edge: .bottom) { accountBar }
      }
      .tracksSharedItemsOwner(userId: userId, isCheckingSession: false, inbox: inbox, reset: inbox.deleteAll)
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

  static func inbox(arguments: [String]) -> SharedItemsInbox {
    let store = SharedItemStore(
      directory: FileManager.default.temporaryDirectory.appending(path: "SharedItemsGallery-\(UUID().uuidString)"))
    store.setOwner(userId)
    if !arguments.contains("--shared-items-empty") { seed(store) }
    let inbox = SharedItemsInbox(store: store, isShipped: true)
    inbox.reload()
    return inbox
  }

  private static func seed(_ store: SharedItemStore) {
    do {
      try store.add(kind: .event, title: "Winter Prospect Camp", url: URL(string: "https://register.example.com/camp"))
      try store.add(kind: .video, title: "Fall highlights", url: URL(string: "https://youtu.be/example"))
      try store.add(kind: .document, title: "Transcript")
    } catch {
      fatalError("Couldn't seed the shared items gallery: \(error)")
    }
  }
}
#endif
