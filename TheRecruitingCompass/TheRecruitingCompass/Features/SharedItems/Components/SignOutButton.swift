import SwiftUI

enum SignOutWarning {
  static func title(count: Int) -> String {
    count == 1 ? String(localized: "1 shared item will be deleted") : String(localized: "\(count) shared items will be deleted")
  }
}

/// Every button that signs out. Shared items live only on this device and choosing to sign out deletes them, so it asks
/// first when some are waiting.
struct SignOutButton<Label: View>: View {
  var role: ButtonRole?
  var inbox: SharedItemsInbox = .shared
  let action: () async -> Void
  @ViewBuilder let label: () -> Label
  @State private var isWarning = false

  var body: some View {
    Button(role: role) {
      // Something may have been shared since the app last looked.
      inbox.reload()
      if inbox.items.isEmpty {
        Task { await inbox.signOut(action) }
      } else {
        isWarning = true
      }
    } label: {
      label()
    }
    .alert(SignOutWarning.title(count: inbox.items.count), isPresented: $isWarning) {
      Button("Sign out", role: .destructive) { Task { await inbox.signOut(action) } }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("You haven't reviewed them yet. They're saved only on this device, and signing out removes them.")
    }
  }
}
