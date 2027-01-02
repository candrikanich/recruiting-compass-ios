import SwiftUI

struct OffersListView: View {
  @State private var viewModel = OffersListViewModel()
  @Namespace private var rowZoomNamespace

  /// Nothing logged and no form open. An open form outranks both the empty state and the loading skeleton, so a
  /// reload never takes it off the screen.
  private var hasNothingToShow: Bool {
    viewModel.allOffers.isEmpty && !viewModel.showAddForm
  }

  var body: some View {
    SkeletonReveal(isLoading: viewModel.isLoading && hasNothingToShow) {
      SkeletonListView(label: String(localized: "Loading offers"))
    } content: {
      if hasNothingToShow {
        OfferEmptyState(
          isFilteredEmpty: false,
          onClearFilters: nil,
          onAddOffer: { withAnimation { viewModel.openAddForm() } }
        )
      } else {
        offersListContent
      }
    }
    .navigationTitle("Offers")
    .navigationBarTitleDisplayMode(.inline)
    .writeGated(by: viewModel.writeGate)
    .searchable(
      text: $viewModel.filters.schoolSearch,
      prompt: "Search by school..."
    )
    .refreshable { await viewModel.loadOffers() }
    .task { await viewModel.loadOffers() }
    .onChange(of: viewModel.familyUnitId) { oldValue, newValue in
      // familyManager.loadFamilyData() runs unawaited from Dashboard's
      // .task; loadOffers() silently skips the schools fetch if it's
      // still nil at call time. Re-run once family data lands.
      guard oldValue == nil, newValue != nil else { return }
      Task { await viewModel.loadOffers() }
    }
    .confirmationDialog(
      "Delete offer",
      isPresented: $viewModel.showDeleteConfirmation,
      titleVisibility: .visible
    ) {
      Button("Delete", role: .destructive) {
        Task { await viewModel.deleteOffer() }
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      if let offer = viewModel.offerToDelete {
        Text("Are you sure you want to delete this offer from \(viewModel.schoolName(for: offer.schoolId))? This action cannot be undone.")
      }
    }
    .alert("Error", isPresented: $viewModel.isShowingErrorAlert) {
      Button("Retry") {
        viewModel.errorMessage = nil
        Task { await viewModel.loadOffers() }
      }
      Button("Dismiss", role: .cancel) { viewModel.errorMessage = nil }
    } message: {
      if let error = viewModel.errorMessage {
        Text(error)
      }
    }
    .toolbar {
      ToolbarItemGroup(placement: .topBarTrailing) {
        if viewModel.canCompare {
          Button {
            viewModel.showComparison = true
          } label: {
            Image(systemName: "arrow.left.arrow.right")
              .frame(minWidth: 44, minHeight: 44)
              .contentShape(Rectangle())
          }
          .accessibilityIdentifier("compare_button")
          .accessibilityLabel(String(localized: "Compare \(viewModel.selectedOfferIds.count) offers"))
          .accessibilityHint("Opens side-by-side comparison of selected offers")
        }

        Button {
          withAnimation { viewModel.toggleAddForm() }
        } label: {
          Image(systemName: "plus")
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("add_offer_button")
        .accessibilityLabel(String(localized: "Log new offer"))
        .accessibilityHint("Opens form to log a new offer")
      }
    }
    .sheet(isPresented: $viewModel.showComparison) {
      OfferComparisonSheet(
        offers: viewModel.selectedOffers,
        schoolNameFor: { viewModel.schoolName(for: $0) }
      )
    }
    .toast(
      isShowing: $viewModel.showSuccessToast,
      message: $viewModel.successMessage,
      type: .success,
      duration: 3.0
    )
    .navigationDestination(for: OfferDestination.self) { destination in
      switch destination {
      case .detail(let offerId):
        OfferDetailView(offerId: offerId)
          .navigationTransition(.zoom(sourceID: offerId, in: rowZoomNamespace))
      }
    }
    .accessibilityIdentifier("offers_list")
  }

  // MARK: - List Content

  @ViewBuilder
  private var offersListContent: some View {
    ScrollView {
      LazyVStack(spacing: 0) {
        if !viewModel.allOffers.isEmpty {
          OfferSummaryCards(
            acceptedCount: viewModel.acceptedCount,
            pendingCount: viewModel.pendingCount,
            declinedCount: viewModel.declinedCount
          )
          .padding(.vertical, 8)
        }

        if viewModel.showAddForm {
          AddOfferForm(
            formState: $viewModel.formState,
            schools: viewModel.schools,
            isSubmitting: viewModel.isSubmitting,
            onSave: { Task { await viewModel.createOffer() } },
            onCancel: {
              withAnimation {
                viewModel.formState.reset()
                viewModel.showAddForm = false
              }
            }
          )
          .padding(.horizontal, 16)
          .padding(.vertical, 8)
        }

        if !viewModel.allOffers.isEmpty {
          filteredResults
        }
      }
    }
  }

  @ViewBuilder
  private var filteredResults: some View {
    OfferFilterBar(filters: $viewModel.filters)
      .padding(.vertical, 8)

    FilteredResultsHeader(
      resultCount: viewModel.filteredOffers.count,
      itemName: "offer",
      activeFilterCount: viewModel.filters.activeFilterCount
    )
    .padding(.horizontal, 16)
    .padding(.vertical, 4)

    if viewModel.filteredOffers.isEmpty {
      OfferEmptyState(
        isFilteredEmpty: true,
        onClearFilters: { viewModel.clearFilters() }
      )
    } else {
      offerCards
    }
  }

  @ViewBuilder
  private var offerCards: some View {
    ForEach(viewModel.filteredOffers) { offer in
      NavigationLink(value: OfferDestination.detail(offer.id)) {
        OfferCard(
          offer: offer,
          schoolName: viewModel.schoolName(for: offer.schoolId),
          isSelected: viewModel.selectedOfferIds.contains(offer.id),
          onToggleSelection: { viewModel.toggleSelection(offer.id) },
          onDelete: { viewModel.confirmDelete(offer) }
        )
      }
      .buttonStyle(.plain)
      .matchedTransitionSource(id: offer.id, in: rowZoomNamespace)
      .padding(.horizontal, 16)
      .padding(.vertical, 4)
    }
  }
}

#Preview {
  NavigationStack {
    OffersListView()
  }
  .environment(FamilyManager.shared)
}

#if DEBUG
extension OffersListView {
  /// Test seam: the real screen around an injected view model (services mocked, no backend).
  init(viewModel: OffersListViewModel) {
    self.init()
    _viewModel = State(initialValue: viewModel)
  }
}
#endif
