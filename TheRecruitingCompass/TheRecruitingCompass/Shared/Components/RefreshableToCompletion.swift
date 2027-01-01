import SwiftUI

extension View {
  /// Pull to refresh whose work finishes. SwiftUI cancels the `.refreshable` task as soon as the refresh redraws the
  /// page, which would drop every read after the one that redrew it.
  func refreshableToCompletion(_ action: @escaping @MainActor @Sendable () async -> Void) -> some View {
    refreshable { await Task { await action() }.value }
  }
}
