import Foundation

@Observable
@MainActor
final class GlobalSearchViewModel {
  enum State: Equatable {
    case idle
    case loading
    case loaded(GlobalSearchResults)
  }

  var query = ""
  var scope: SearchScope = .all
  private(set) var context: SearchContext?
  private(set) var state: State = .idle
  private(set) var recents: [String]

  private let service: any GlobalSearching
  private let recentsStore: RecentSearchesStore
  private let debounce: Duration
  private var pending: Task<Void, Never>?
  /// Bumped for every search; a response for an older one is dropped so it can't overwrite newer results.
  private var generation = 0

  init(
    service: any GlobalSearching = GlobalSearchServiceImpl(),
    recentsStore: RecentSearchesStore = .shared,
    debounce: Duration = .milliseconds(300)
  ) {
    self.service = service
    self.recentsStore = recentsStore
    self.debounce = debounce
    self.recents = recentsStore.recents(for: .global)
  }

  nonisolated deinit {}

  /// A family or athlete switch re-runs the search, so results (and the event ids they open) match the new scope.
  func updateContext(_ newContext: SearchContext?) {
    guard newContext != context else { return }
    context = newContext
    scheduleSearch(debounced: false)
  }

  /// Typing waits out the debounce; a scope change or retry searches at once.
  func scheduleSearch(debounced: Bool = true) {
    pending?.cancel()
    generation += 1
    let current = generation
    guard !SearchQuery.sanitized(query).isEmpty, let context else {
      state = .idle
      return
    }
    state = .loading
    let text = query
    let types = scope.types
    let delay = debounced ? debounce : .zero
    pending = Task { [weak self] in
      if delay > .zero {
        try? await Task.sleep(for: delay)
        guard !Task.isCancelled else { return }
      }
      guard let self else { return }
      let results = await Self.run(service: self.service, types: types, text: text, context: context)
      guard current == self.generation else { return }
      self.state = .loaded(results)
    }
  }

  /// Waits for the search in flight; for tests.
  func settle() async { await pending?.value }

  func recordRecent(_ text: String? = nil) {
    recentsStore.record(text ?? query, for: .global)
    recents = recentsStore.recents(for: .global)
  }

  func clearRecents() {
    recentsStore.clear(.global)
    recents = []
  }

  private nonisolated static func run(
    service: any GlobalSearching, types: [SearchResultType], text: String, context: SearchContext
  ) async -> GlobalSearchResults {
    await withTaskGroup(of: (SearchResultType, [GlobalSearchHit]?).self) { group in
      for type in types {
        group.addTask { (type, try? await service.search(type, text: text, context: context)) }
      }
      var results = GlobalSearchResults()
      for await (type, hits) in group {
        if let hits { results.hits[type] = hits } else { results.failed.insert(type) }
      }
      return results
    }
  }
}
