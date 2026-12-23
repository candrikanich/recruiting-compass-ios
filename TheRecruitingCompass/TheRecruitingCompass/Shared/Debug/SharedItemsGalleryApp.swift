#if DEBUG
import SwiftUI

/// Debug-only launch target (`--shared-items-gallery`): the real shared items list and sign-out button over a temporary
/// folder seeded with three items, so UI tests reach them without the share extension, a backend or a sign-in.
/// `--shared-items-empty` seeds nothing. `--shared-items-arriving` also seeds nothing and swaps the list for a button that
/// saves an item without telling the app, as sharing from Safari in Split View does. Compiled out of Release.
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
      SharedItemsView(inbox: inbox)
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
