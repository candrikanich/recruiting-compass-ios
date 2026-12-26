import SwiftUI

struct OfferDetailView: View {
  let offerId: String

  @State private var viewModel: OfferDetailViewModel
  @State private var isPushSettled = false
  @Environment(\.dismiss) private var dismiss

  init(offerId: String) {
    self.offerId = offerId
    _viewModel = State(initialValue: OfferDetailViewModel(offerId: offerId))
  }

  var body: some View {
    Group {
      if viewModel.offer == nil, let error = viewModel.errorMessage {
        ScrollView {
          InlineErrorView(
            message: error,
            onRetry: { Task { await viewModel.loadOffer() } }
          )
          .padding(.top, 100)
        }
      } else {
        SkeletonReveal(isLoading: PushSettle.gate(viewModel.offer, isSettled: isPushSettled) == nil) {
          DetailSkeleton(label: String(localized: "Loading offer details"))
        } content: {
          ScrollView { offerContent }
        }
      }
    }
    .navigationTitle("Offer details")
    .navigationBarTitleDisplayMode(.inline)
    .onPushSettled($isPushSettled)
    .writeGated(by: viewModel.writeGate)
    .toolbar(.hidden, for: .tabBar)
    .refreshable {
      await viewModel.loadOffer()
    }
    .task {
      await viewModel.loadOffer()
    }
    .alert(
      viewModel.activeAlert?.title ?? "",
      isPresented: $viewModel.isShowingActiveAlert,
      presenting: viewModel.activeAlert
    ) { alert in
      switch alert {
      case .deleteConfirmation:
        Button("Delete", role: .destructive) {
          Task {
            if await viewModel.deleteOffer() {
              dismiss()
            }
          }
        }
        Button("Cancel", role: .cancel) {}
      case .error, .deleteError:
        Button("Got it", role: .cancel) {}
      }
    } message: { alert in
      switch alert {
      case .error(let message):
        Text(message)
      case .deleteConfirmation:
        Text("This will permanently delete this offer. This action cannot be undone.")
      case .deleteError(let message):
        Text(message)
      }
    }
  }

  // MARK: - Offer Content

  @ViewBuilder
  private var offerContent: some View {
    if let offer = viewModel.offer {
      VStack(spacing: 20) {
        OfferHeaderView(
          status: offer.status,
          schoolName: viewModel.schoolName,
          offerType: offer.offerType
        )

        OfferFinancialSummary(
          formattedAmount: offer.formattedAmount,
          formattedPercentage: offer.formattedPercentage,
          deadlineText: viewModel.deadlineDisplayText,
          deadlineUrgency: offer.deadlineUrgency,
          formattedDeadlineDate: viewModel.formattedDeadlineDate
        )

        if !viewModel.isEditing {
          OfferDetailsGrid(
            offerDate: viewModel.formattedOfferDate,
            deadlineDate: viewModel.formattedDeadlineDate,
            conditions: offer.conditions,
            notes: offer.notes
          )
        }

        ScholarshipCalculatorView(
          initialAmount: offer.scholarshipAmount,
          initialPercentage: offer.scholarshipPercentage,
          onSaveToOffer: { amount, pct in
            viewModel.applyCalculatorValues(amount: amount, percentage: pct)
          }
        )

        if viewModel.isEditing {
          OfferEditForm(
            editData: $viewModel.editData,
            isUpdating: viewModel.isUpdating,
            onSave: { await viewModel.saveChanges() },
            onCancel: { viewModel.cancelEditing() }
          )
        }

        actionButtons
      }
      .padding(.bottom, 24)
    }
  }

  // MARK: - Action Buttons

  @ViewBuilder
  private var actionButtons: some View {
    Group {
      if !viewModel.isEditing {
        HStack(spacing: 12) {
          Button {
            viewModel.startEditing()
          } label: {
            Label("Edit", systemImage: "pencil")
              .frame(maxWidth: .infinity, minHeight: 44)
              .padding(.vertical, 8)
          }
          .buttonStyle(.borderedProminent)
          .accessibilityIdentifier("offer-edit-button")
          .accessibilityLabel(String(localized: "Edit offer"))
          .accessibilityHint("Opens edit form for this offer")

          Button(role: .destructive) {
            viewModel.confirmDelete()
          } label: {
            Label("Delete", systemImage: "trash")
              .frame(maxWidth: .infinity, minHeight: 44)
              .padding(.vertical, 8)
          }
          .buttonStyle(.bordered)
          .tint(Color.errorRed)
          .accessibilityIdentifier("offer-delete-button")
          .accessibilityLabel(String(localized: "Delete offer"))
          .accessibilityHint("Permanently removes this offer")
        }
        .padding(.horizontal)
      }
    }
  }
}

#if DEBUG
extension OfferDetailView {
  /// Test seam: the real screen around an injected view model (services mocked, no backend).
  init(offerId: String, viewModel: OfferDetailViewModel) {
    self.init(offerId: offerId)
    _viewModel = State(initialValue: viewModel)
  }
}
#endif

#Preview {
  NavigationStack {
    OfferDetailView(offerId: "preview-offer-1")
  }
}
