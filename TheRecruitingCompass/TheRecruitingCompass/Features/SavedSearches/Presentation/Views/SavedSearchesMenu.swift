import SwiftUI

/// The "Saved" menu on the Schools and Coaches lists: apply a saved search, save the current one, or open the
/// manage sheet (favorite, delete). The list view owns the search text and filters; this view only reports
/// which search to apply and is told what the current search is.
struct SavedSearchesMenu: View {
  let viewModel: SavedSearchesViewModel
  /// False when there is no text or filter a saved search could store.
  let canSaveCurrentSearch: Bool
  let currentQuery: String
  let currentFilters: SavedSearchFilters
  let onApply: (SavedSearch) -> Void

  @State private var isSaving = false
  @State private var isManaging = false

  var body: some View {
    Menu {
      menuContent
    } label: {
      Label("Saved", systemImage: "bookmark")
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
    .accessibilityLabel(String(localized: "Saved searches"))
    .accessibilityIdentifier("savedSearchesMenu")
    .writeGated(by: viewModel.writeGate)
    .sheet(isPresented: $isSaving) {
      SaveSearchSheet(viewModel: viewModel, query: currentQuery, filters: currentFilters)
    }
    .sheet(isPresented: $isManaging) {
      ManageSavedSearchesSheet(viewModel: viewModel, onApply: onApply)
    }
  }

  @ViewBuilder
  private var menuContent: some View {
    switch viewModel.phase {
    case .loading:
      Text("Loading saved searches...")
    case .failed(let message):
      Text(message)
      Button("Try again") { Task { await viewModel.load() } }
    case .loaded:
      if viewModel.searches.isEmpty {
        Text("No saved searches yet")
      } else {
        ForEach(viewModel.searches) { search in
          Button {
            onApply(search)
          } label: {
            Label(search.name, systemImage: search.isFavorite ? "star.fill" : "bookmark")
          }
        }
      }
    }
    Divider()
    if canSaveCurrentSearch {
      Button("Save this search") {
        guard !viewModel.writeGate.blocksWrite() else { return }
        isSaving = true
      }
    }
    if !viewModel.searches.isEmpty {
      Button("Manage saved searches") { isManaging = true }
    }
  }
}

/// Recent searches under the search field while it is focused and empty.
private struct RecentSearchSuggestions: ViewModifier {
  let viewModel: SavedSearchesViewModel
  @Binding var text: String

  func body(content: Content) -> some View {
    content
      .onSubmit(of: .search) { viewModel.recordRecent(text) }
      .searchSuggestions {
        if text.isEmpty, !viewModel.recents.isEmpty {
          Section {
            ForEach(viewModel.recents, id: \.self) { recent in
              Text(recent).searchCompletion(recent)
            }
            Button("Clear") { viewModel.clearRecents() }
              .accessibilityLabel(String(localized: "Clear recent searches"))
          } header: {
            Text("Recent searches")
          }
        }
      }
  }
}

extension View {
  /// Adds the list's last 10 recent searches (this device only) beneath its `.searchable` field.
  func recentSearchSuggestions(_ viewModel: SavedSearchesViewModel, text: Binding<String>) -> some View {
    modifier(RecentSearchSuggestions(viewModel: viewModel, text: text))
  }
}
