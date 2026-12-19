import SwiftUI

/// Global search: one field across schools, coaches, interactions and events (#836). The iPad sidebar's
/// Search item, or a sheet from the Dashboard header on compact widths (pass `onClose`).
struct GlobalSearchView: View {
  let onOpen: (SidebarRoute) -> Void
  private let onClose: (() -> Void)?
  @State private var viewModel: GlobalSearchViewModel
  @FocusState private var isFieldFocused: Bool
  @Environment(FamilyManager.self) private var familyManager
  @Environment(AuthManager.self) private var authManager

  @MainActor
  init(
    viewModel: GlobalSearchViewModel? = nil, onClose: (() -> Void)? = nil, onOpen: @escaping (SidebarRoute) -> Void
  ) {
    self._viewModel = State(initialValue: viewModel ?? GlobalSearchViewModel())
    self.onClose = onClose
    self.onOpen = onOpen
  }

  private var context: SearchContext? {
    guard let familyUnitId = familyManager.resolvedFamilyUnitId else { return nil }
    return SearchContext(familyUnitId: familyUnitId, eventsUserId: familyManager.selectedAthlete?.userId ?? authManager.user?.id)
  }

  var body: some View {
    NavigationStack {
      VStack(spacing: 0) {
        scopeChips
        content
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      .navigationTitle("Search")
      .searchable(
        text: $viewModel.query,
        placement: .navigationBarDrawer(displayMode: .always),
        prompt: Text("Schools, coaches, interactions, events"))
      .searchFocused($isFieldFocused)
      .onSubmit(of: .search) { viewModel.recordRecent() }
      .onChange(of: viewModel.query) { viewModel.scheduleSearch() }
      .onChange(of: viewModel.scope) { viewModel.scheduleSearch(debounced: false) }
      .onChange(of: context, initial: true) { _, newContext in
        viewModel.updateContext(newContext)
      }
      .toolbar {
        if let onClose {
          ToolbarItem(placement: .cancellationAction) {
            Button("Done", action: onClose)
          }
        }
      }
      // A sheet opens because the person tapped Search, so go straight to typing.
      .task { if onClose != nil { isFieldFocused = true } }
    }
  }

  @ViewBuilder
  private var scopeChips: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        ForEach(SearchScope.allCases) { scope in
          let selected = viewModel.scope == scope
          Button { viewModel.scope = scope } label: {
            Text(scope.title)
              .font(.brand(.subheadline, weight: selected ? .semibold : .regular))
              .padding(.horizontal, 14)
              .frame(minHeight: 44)
              .background(selected ? Color.accentColor.opacity(0.15) : Color(.secondarySystemBackground), in: Capsule())
              .foregroundStyle(selected ? Color.accentColor : Color.primary)
          }
          .buttonStyle(.plain)
          .accessibilityAddTraits(selected ? .isSelected : [])
          .accessibilityIdentifier("search.scope.\(scope.id)")
        }
      }
      .padding(.horizontal)
      .padding(.vertical, 6)
    }
  }

  @ViewBuilder
  private var content: some View {
    switch viewModel.state {
    case .idle:
      if viewModel.recents.isEmpty {
        ContentUnavailableView(
          "Search everything",
          systemImage: "magnifyingglass",
          description: Text("Find schools, coaches, interactions, and events."))
      } else {
        recentsList
      }
    case .loading:
      ProgressView("Searching")
    case .loaded(let results):
      if results.allFailed(of: viewModel.scope.types) {
        ContentUnavailableView {
          Label("Search didn't load", systemImage: "exclamationmark.triangle")
        } description: {
          Text("Try again in a moment.")
        } actions: {
          Button("Try again") { viewModel.scheduleSearch(debounced: false) }
        }
      } else if results.hasNoMatches {
        ContentUnavailableView.search(text: viewModel.query)
      } else {
        resultsList(results)
      }
    }
  }

  @ViewBuilder
  private var recentsList: some View {
    List {
      Section {
        ForEach(viewModel.recents, id: \.self) { recent in
          Button {
            viewModel.query = recent
          } label: {
            Label(recent, systemImage: "clock.arrow.circlepath")
          }
          .foregroundStyle(.primary)
        }
      } header: {
        HStack {
          Text("Recent searches")
          Spacer()
          Button("Clear") { viewModel.clearRecents() }
            .font(.brand(.subheadline))
            .accessibilityLabel(String(localized: "Clear recent searches"))
        }
      }
    }
    .listStyle(.insetGrouped)
  }

  private func resultsList(_ results: GlobalSearchResults) -> some View {
    List {
      ForEach(viewModel.scope.types, id: \.self) { type in
        if results.failed.contains(type) {
          Section(type.title) {
            Button {
              viewModel.scheduleSearch(debounced: false)
            } label: {
              Label(String(localized: "\(type.title) didn't load. Try again."), systemImage: "exclamationmark.triangle")
            }
          }
        } else if let hits = results.hits[type], !hits.isEmpty {
          Section(type.title) {
            ForEach(hits) { hit in
              Button {
                viewModel.recordRecent()
                onOpen(hit.route)
              } label: {
                SearchHitRow(hit: hit)
              }
              .foregroundStyle(.primary)
            }
          }
        }
      }
    }
    .listStyle(.insetGrouped)
    .scrollDismissesKeyboard(.immediately)
  }
}

private struct SearchHitRow: View {
  let hit: GlobalSearchHit

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: hit.type.systemImage)
        .foregroundStyle(Color.accentColor)
        .frame(width: 28)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text(hit.title)
          .font(.brand(.body))
          .lineLimit(2)
        if let subtitle = hit.subtitle {
          Text(subtitle)
            .font(.brand(.caption))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
      }
    }
    .accessibilityElement(children: .combine)
  }
}

#Preview {
  GlobalSearchView { _ in }
    .environment(FamilyManager.shared)
    .environment(AuthManager.shared)
}
