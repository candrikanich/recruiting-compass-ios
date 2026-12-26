import Foundation

/// Turns a burst of triggers (e.g. one realtime event per row of a bulk import) into a single action that runs
/// once the burst has been quiet for `delay`.
@MainActor
final class RefreshDebouncer {
  nonisolated deinit {}

  private let delay: Duration
  private var pending: Task<Void, Never>?

  init(delay: Duration = .seconds(1)) {
    self.delay = delay
  }

  func schedule(_ action: @escaping @MainActor () async -> Void) {
    pending?.cancel()
    pending = Task { [delay] in
      try? await Task.sleep(for: delay)
      guard !Task.isCancelled else { return }
      // Unstructured so the next burst cancels the wait, never an action already running.
      Task { await action() }
    }
  }

  func cancel() {
    pending?.cancel()
    pending = nil
  }
}
