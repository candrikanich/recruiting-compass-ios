import SwiftUI

struct CoachesListView: View {
  private let prefilterSchoolId: Binding<String?>?

  @State private var viewModel = CoachesListViewModel()
  @State private var savedSearches = SavedSearchesFactory.makeViewModel(for: .coaches)
  @State private var quickCommunicationContext: QuickCommunicationContext?
  @Environment(FamilyManager.self) private var familyManager
  @Environment(AuthManager.self) private var authManager
  @Environment(FeatureFlagStore.self) private var featureFlags: FeatureFlagStore?
  @State private var navigationPath = NavigationPath()
  @Namespace private var rowZoomNamespace
  @Binding private var externalNavigationPath: NavigationPath

  init(prefilterSchoolId: Binding<String?>? = nil, navigationPath: Binding<NavigationPath>? = nil) {
    self.prefilterSchoolId = prefilterSchoolId
    self._externalNavigationPath = navigationPath ?? .constant(NavigationPath())
  }

  /// Applies an incoming school prefilter to the view model, then clears the
  /// source binding so the one-shot command can't get stuck (re-tapping "Manage
  /// Coaches" for the same school re-fires because the value changes from nil).
  private func consumePrefilterSchool() {
    guard let schoolId = prefilterSchoolId?.wrappedValue else { return }
    viewModel.filters.schoolId = schoolId
    prefilterSchoolId?.wrappedValue = nil
  }

  var body: some View {
    NavigationStack(path: $navigationPath) {
      contentView
        .navigationTitle("Coaches")
      .searchable(
        text: $viewModel.filters.searchText,
        prompt: "Search coaches..."
      )
      .recentSearchSuggestions(savedSearches, text: $viewModel.filters.searchText)
      .writeGated(by: viewModel.writeGate)
      .refreshable { await viewModel.loadCoaches() }
      .task { await savedSearches.load() }
      .onChange(of: familyManager.familySwitchCount) {
        Task { await savedSearches.familyDidChange() }
      }
      .task {
        await viewModel.loadCoaches()
        consumePrefilterSchool()
      }
      .onChange(of: prefilterSchoolId?.wrappedValue) { _, _ in
        consumePrefilterSchool()
      }
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          Button {
            navigationPath.append(CoachDestination.add)
          } label: {
            Image(systemName: "plus")
              .frame(minWidth: 44, minHeight: 44)
              .contentShape(Rectangle())
          }
          .accessibilityLabel(String(localized: "Add new coach"))
          .accessibilityHint("Opens form to add a new coach")
        }
        ToolbarItem(placement: .topBarTrailing) {
          Button {
            viewModel.prepareCoachExport()
          } label: {
            Image(systemName: "square.and.arrow.up")
              .frame(minWidth: 44, minHeight: 44)
              .contentShape(Rectangle())
          }
          .disabled(viewModel.filteredCoaches.isEmpty)
          .accessibilityLabel(String(localized: "Export coaches to CSV"))
        }
      }
      .sheet(item: Bindable(viewModel).exportFileURL) { url in
        ActivityShareSheet(activityItems: [url])
          .onDisappear { viewModel.cleanupExport(url: url) }
      }
        .navigationDestination(for: CoachDestination.self) { destination in
          destinationView(for: destination)
        }
    }
    .sheet(item: $quickCommunicationContext) { context in
      QuickCommunicationView(context: context)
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

  private func applySavedSearch(_ search: SavedSearch) {
    viewModel.filters = viewModel.filters.restoring(search)
    Task { await savedSearches.recordUse(search) }
  }

  // MARK: - Content View

  @ViewBuilder
  private var contentView: some View {
    VStack(spacing: 0) {
      if let loadError = viewModel.errorMessage {
        ErrorBanner(message: loadError) { viewModel.errorMessage = nil }
          .padding(.horizontal)
      }
      SkeletonReveal(isLoading: viewModel.isLoading && viewModel.allCoaches.isEmpty) {
        SkeletonListView(label: String(localized: "Loading coaches"))
      } content: {
        coachesStateContent
      }
    }
  }

  @ViewBuilder
  private var coachesStateContent: some View {
    if viewModel.allSchools.isEmpty {
      CoachEmptyState(
        isFilteredEmpty: false,
        noSchools: true,
        onClearFilters: nil
      )
    } else if viewModel.allCoaches.isEmpty {
      CoachEmptyState(
        isFilteredEmpty: false,
        noSchools: false,
        onClearFilters: nil,
        onAddCoach: { navigationPath.append(CoachDestination.add) }
      )
    } else {
      coachListContent
    }
  }

  // MARK: - Destination View

  @ViewBuilder
  private func destinationView(for destination: CoachDestination) -> some View {
    switch destination {
    case .detail(let coachId):
      CoachDetailView(
        coachId: coachId,
        allCoaches: viewModel.allCoaches,
        allSchools: viewModel.allSchools
      )
      .navigationTransition(.zoom(sourceID: coachId, in: rowZoomNamespace))
    case .add:
      AddCoachView(
        coachesService: viewModel.coachesService,
        familyUnitId: familyManager.resolvedFamilyUnitId,
        userId: authManager.user?.id ?? "",
        navigationPath: $navigationPath
      )
    case .addSchool:
      // Opened from Add Coach's "no schools" state: return to Add Coach, which reloads its schools
      // on appear, so the user can finish adding the coach.
      AddSchoolView(
        schoolsService: SchoolsServiceImpl(supabaseManager: .shared),
        familyUnitId: familyManager.resolvedFamilyUnitId,
        userId: authManager.user?.id ?? "",
        navigationPath: $navigationPath,
        onSaved: { _ in
          if !navigationPath.isEmpty { navigationPath.removeLast() }
        }
      )
    case .filteredBySchool(let schoolId):
      CoachesListView(prefilterSchoolId: .constant(schoolId))
    }
  }

  // MARK: - List Content

  @ViewBuilder
  private var coachListContent: some View {
    ScrollView {
      LazyVStack(spacing: 0) {
        if !viewModel.allCoaches.isEmpty {
          CoachAnalyticsCards(analytics: viewModel.analytics)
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

        filterSection

        if viewModel.filters.hasActiveFilters {
          ActiveFilterChips(filters: $viewModel.filters, schoolName: viewModel.schoolName(for:))
            .padding(.vertical, 8)
        }

        resultsHeader

        if viewModel.filteredCoaches.isEmpty {
          CoachEmptyState(
            isFilteredEmpty: true,
            onClearFilters: { viewModel.clearFilters() }
          )
        } else {
          coachCards
        }
      }
    }
  }

  @ViewBuilder
  private var filterSection: some View {
    CoachFilterBar(filters: $viewModel.filters)
      .padding(.vertical, 8)
  }

  @ViewBuilder
  private var resultsHeader: some View {
    FilteredResultsHeader(
      resultCount: viewModel.resultCount,
      itemName: "coach",
      itemNamePlural: "coaches",
      activeFilterCount: viewModel.activeFilterCount
    )
    .padding(.horizontal, 16)
    .padding(.vertical, 4)
  }

  @ViewBuilder
  private var coachCards: some View {
    AdaptiveListView(items: viewModel.filteredCoaches) { coach in
      Button {
        navigationPath.append(CoachDestination.detail(coach.id))
      } label: {
        CoachCardView(
          coach: coach,
          variant: .full,
          showSchoolMeta: viewModel.filters.schoolId == nil,
          schoolName: viewModel.schoolName(for: coach.schoolId),
          schoolLogoUrl: viewModel.schoolLogoUrl(for: coach.schoolId),
          schoolInitials: viewModel.schoolInitials(for: coach.schoolId),
          onQuickCommunication: { context in
            quickCommunicationContext = context
          }
        )
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
      }
      .buttonStyle(.pressableCard)
      .matchedTransitionSource(id: coach.id, in: rowZoomNamespace)
      .contextMenu {
        if featureFlags.isEnabled(.athleteMessages) {
          Button {
            quickCommunicationContext = QuickCommunicationContext(
              coach: coach,
              schoolName: viewModel.schoolName(for: coach.schoolId)
            )
          } label: {
            Label("Quick communication", systemImage: "envelope.badge")
          }
        }
      }
    }
  }
}

#Preview {
  NavigationStack {
    CoachesListView()
  }
  .environment(FamilyManager.shared)
  .environment(AuthManager.shared)
}

#if DEBUG
extension CoachesListView {
  /// Test seam: the real screen around an injected view model (services mocked, no backend).
  init(viewModel: CoachesListViewModel) {
    self.init()
    _viewModel = State(initialValue: viewModel)
  }
}
#endif
