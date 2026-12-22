import SwiftUI

struct SchoolsListView: View {
  @State private var viewModel = SchoolsFactory.makeListViewModel()
  @State private var savedSearches = SavedSearchesFactory.makeViewModel(for: .schools)
  @Environment(FamilyManager.self) private var familyManager
  @Environment(AuthManager.self) private var authManager
  @State private var navigationPath = NavigationPath()
  @Namespace private var rowZoomNamespace
  @Binding private var externalNavigationPath: NavigationPath

  init(navigationPath: Binding<NavigationPath>? = nil) {
    self._externalNavigationPath = navigationPath ?? .constant(NavigationPath())
  }

  var body: some View {
    NavigationStack(path: $navigationPath) {
      VStack(spacing: 0) {
      if let loadError = viewModel.errorMessage {
        ErrorBanner(message: loadError) { viewModel.errorMessage = nil }
          .padding(.horizontal)
      }
      LoadableContent(
        isLoading: viewModel.isLoading,
        isEmpty: viewModel.allSchools.isEmpty,
        loadingMessage: "Loading schools...",
        skeleton: SkeletonListView(label: String(localized: "Loading schools"))
      ) {
        SchoolEmptyState(
          isFiltered: false,
          onClearFilters: {},
          onAddSchool: { navigationPath.append(SchoolDestination.add) }
        )
      } content: {
        schoolListContent
      }
    }
    .navigationTitle("Schools")
    .searchable(
      text: $viewModel.filters.searchText,
      prompt: "Search schools..."
    )
    .recentSearchSuggestions(savedSearches, text: $viewModel.filters.searchText)
    .writeGated(by: viewModel.writeGate)
    .refreshable { await viewModel.loadSchools() }
    .task { await viewModel.loadSchools() }
    .task { await savedSearches.load() }
    .onChange(of: familyManager.familySwitchCount) {
      Task { await savedSearches.familyDidChange() }
    }
    .confirmationDialog(
      "Delete school",
      isPresented: $viewModel.showDeleteConfirmation,
      titleVisibility: .visible
    ) {
      Button("Delete", role: .destructive) {
        Task { await viewModel.deleteSchool() }
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      if let school = viewModel.schoolToDelete {
        Text("Are you sure you want to delete \(school.name)? This action cannot be undone.")
      }
    }
    .alert("Error", isPresented: $viewModel.isShowingDeleteError) {
    } message: {
      if let error = viewModel.deleteErrorMessage {
        Text(error)
      }
    }
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          Button {
            navigationPath.append(SchoolDestination.add)
          } label: {
          Image(systemName: "plus")
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(String(localized: "Add new school"))
        .accessibilityHint("Opens form to add a new school")
        }
        ToolbarItem(placement: .topBarTrailing) {
          Menu {
            Button {
              Task { await viewModel.prepareSchoolExport() }
            } label: {
              Label(String(localized: "Export schools to CSV"), systemImage: "square.and.arrow.up")
            }
            .disabled(viewModel.filteredSchools.isEmpty || viewModel.isExporting)
          } label: {
            Image(systemName: "ellipsis.circle")
              .frame(minWidth: 44, minHeight: 44)
              .contentShape(Rectangle())
          }
          .accessibilityLabel(String(localized: "More actions"))
        }
      }
      .sheet(item: Bindable(viewModel).exportFileURL) { url in
        ActivityShareSheet(activityItems: [url])
          .onDisappear { viewModel.cleanupExport(url: url) }
      }
      .navigationDestination(for: SchoolDestination.self) { destination in
        switch destination {
        case .detail(let schoolId):
          SchoolDetailView(schoolId: schoolId)
            .navigationTransition(.zoom(sourceID: schoolId, in: rowZoomNamespace))
        case .add:
          AddSchoolView(
            schoolsService: viewModel.schoolsService,
            familyUnitId: FamilyUnitID.normalized(familyManager.currentMember?.familyUnitId),
            userId: authManager.user?.id ?? "",
            navigationPath: $navigationPath
          )
        }
      }
    }
    .toast(
      isShowing: $viewModel.showSuccessToast,
      message: $viewModel.successMessage,
      type: .success,
      duration: 3.0
    )
    .onChange(of: externalNavigationPath, initial: true) { _, newPath in
      guard !newPath.isEmpty else { return }
      navigationPath = newPath
      externalNavigationPath = NavigationPath()
    }
  }

  // MARK: - List Content

  @ViewBuilder
  private var schoolListContent: some View {
    ScrollView {
      LazyVStack(spacing: 0) {
        if !viewModel.allSchools.isEmpty {
          SchoolAnalyticsCards(analytics: viewModel.analytics)
            .padding(.bottom, 8)
        }

        SavedSearchesMenu(
          viewModel: savedSearches,
          canSaveCurrentSearch: viewModel.filters.canSaveSearch,
          currentQuery: viewModel.filters.searchText,
          currentFilters: viewModel.filters.savedSearchFilters,
          onApply: applySavedSearch
        )
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.horizontal)

        SchoolFilterBar(
          filters: $viewModel.filters,
          availableStates: viewModel.availableStates,
          hasHomeLocation: viewModel.homeLocation != nil
        )
        .padding(.bottom, 8)

        if viewModel.activeFilterCount > 0 {
          SchoolActiveFilterChips(
            filters: $viewModel.filters,
            onClearAll: { viewModel.clearFilters() }
          )
          .padding(.bottom, 8)
        }

        if viewModel.showWarningBanner {
          WarningBanner(
            title: "Large school list",
            message: "You're tracking \(viewModel.allSchools.count) schools. Consider using filters to focus on your top choices."
          )
          .padding(.horizontal)
          .padding(.bottom, 8)
        }

        FilteredResultsHeader(
          resultCount: viewModel.resultCount,
          itemName: "school",
          activeFilterCount: viewModel.activeFilterCount
        )
        .padding(.horizontal)
        .padding(.bottom, 12)

        if viewModel.filteredSchools.isEmpty {
          SchoolEmptyState(
            isFiltered: true,
            onClearFilters: { viewModel.clearFilters() }
          )
        } else {
          schoolCards
        }
      }
    }
  }

  private func applySavedSearch(_ search: SavedSearch) {
    viewModel.filters = viewModel.filters.restoring(search)
    Task { await savedSearches.recordUse(search) }
  }

  // MARK: - School Cards

  @ViewBuilder
  private var schoolCards: some View {
    AdaptiveListView(items: viewModel.filteredSchools) { school in
      SchoolCardView(
        school: school,
        onToggleFavorite: {
          Task { await viewModel.toggleFavorite(school: school) }
        },
        onDelete: { viewModel.confirmDelete(school: school) },
        onOpen: { navigationPath.append(SchoolDestination.detail(school.id)) },
        overall: viewModel.overallFit(for: school)
      )
      .padding(.horizontal)
      .padding(.bottom, 12)
      .matchedTransitionSource(id: school.id, in: rowZoomNamespace)
    }
  }
}

#Preview {
  SchoolsListView()
  .environment(FamilyManager.shared)
  .environment(AuthManager.shared)
}

#if DEBUG
extension SchoolsListView {
  /// Test seam: the real screen around an injected view model (services mocked, no backend).
  init(viewModel: SchoolsListViewModel) {
    self.init()
    _viewModel = State(initialValue: viewModel)
  }
}
#endif
