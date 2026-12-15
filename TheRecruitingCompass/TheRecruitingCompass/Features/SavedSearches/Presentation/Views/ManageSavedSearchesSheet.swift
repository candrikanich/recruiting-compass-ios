import SwiftUI

/// The full saved-search list: tap to apply, star to favorite, swipe to delete.
struct ManageSavedSearchesSheet: View {
  let viewModel: SavedSearchesViewModel
  let onApply: (SavedSearch) -> Void

  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      content
        .navigationTitle("Saved searches")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .confirmationAction) {
            Button("Done") { dismiss() }
          }
        }
    }
    .onDisappear { viewModel.actionError = nil }
  }

  @ViewBuilder
  private var content: some View {
    switch viewModel.phase {
    case .loading:
      ProgressView("Loading saved searches...")
    case .failed(let message):
      ContentUnavailableView {
        Label(message, systemImage: "exclamationmark.triangle")
      } actions: {
        Button("Try again") { Task { await viewModel.load() } }
      }
    case .loaded where viewModel.searches.isEmpty:
      ContentUnavailableView(
        "No saved searches yet",
        systemImage: "bookmark",
        description: Text("Save frequently used searches for quick access")
      )
    case .loaded:
      List {
        if let error = viewModel.actionError {
          Text(error).foregroundStyle(Color.errorRed)
        }
        ForEach(viewModel.searches) { search in
          row(search)
        }
      }
    }
  }

  private func row(_ search: SavedSearch) -> some View {
    HStack {
      Button {
        onApply(search)
        dismiss()
      } label: {
        VStack(alignment: .leading, spacing: 2) {
          Text(search.name).font(.body)
          if let detail = detail(for: search) {
            Text(detail).font(.caption).foregroundStyle(.secondary)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      Button {
        Task { await viewModel.toggleFavorite(search) }
      } label: {
        Image(systemName: search.isFavorite ? "star.fill" : "star")
          .foregroundStyle(search.isFavorite ? Color.accentColor : Color.secondary)
          .frame(minWidth: 44, minHeight: 44)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(
        search.isFavorite
          ? String(localized: "Remove \(search.name) from favorites")
          : String(localized: "Add \(search.name) to favorites")
      )
    }
    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
      Button(role: .destructive) {
        Task { await viewModel.delete(search) }
      } label: {
        Label("Delete", systemImage: "trash")
      }
      .accessibilityLabel(String(localized: "Delete saved search \(search.name)"))
    }
  }

  private func detail(for search: SavedSearch) -> String? {
    let parts = [search.query, search.description].compactMap { $0 }.filter { !$0.isEmpty }
    return parts.isEmpty ? nil : parts.joined(separator: " • ")
  }
}
