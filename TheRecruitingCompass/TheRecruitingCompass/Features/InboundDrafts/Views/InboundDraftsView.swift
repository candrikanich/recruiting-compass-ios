import SwiftUI

/// Review queue for coach emails forwarded to the family's inbound address.
/// Reached from the More menu's "Forwarded emails" row and from a notification tap
/// with `relatedEntityType == "inbound_email_draft"`.
struct InboundDraftsView: View {
  @State private var viewModel = InboundDraftsViewModel()

  var body: some View {
    draftsBody.featureGated(.inboundDrafts)
  }

  @ViewBuilder
  private var draftsBody: some View {
    contentView
      .navigationTitle("Forwarded emails")
      .navigationBarTitleDisplayMode(.inline)
      .writeGated(by: viewModel.writeGate)
      .refreshable { await viewModel.load() }
      .task { await viewModel.load() }
      .toast(
        isShowing: $viewModel.showToast,
        message: $viewModel.toastMessage,
        type: viewModel.toastType,
        duration: 4.0
      )
      .sheet(item: $viewModel.draftToReview) { draft in
        if let userId = viewModel.currentUserId {
          NavigationStack {
            AddInteractionView(
              interactionsService: InteractionsServiceImpl(supabaseManager: .shared),
              familyUnitId: draft.familyUnitId,
              userId: userId,
              draftToConfirm: draft,
              onLogged: { _ in viewModel.handleDraftConfirmed(draft.id) }
            )
          }
        }
      }
      .accessibilityIdentifier("inbound_drafts_list")
  }

  @ViewBuilder
  private var contentView: some View {
    if viewModel.isLoading && viewModel.drafts.isEmpty {
      SkeletonListView(label: String(localized: "Loading drafts"))
    } else if let errorMessage = viewModel.errorMessage, viewModel.drafts.isEmpty {
      ContentUnavailableView {
        Label("Couldn't load drafts", systemImage: "exclamationmark.triangle")
      } description: {
        Text(errorMessage)
      } actions: {
        Button("Retry") { Task { await viewModel.loadDrafts() } }
          .buttonStyle(.tapTarget)
      }
    } else if viewModel.drafts.isEmpty {
      emptyState
    } else {
      draftList
    }
  }

  @ViewBuilder
  private var emptyState: some View {
    ScrollView {
      VStack(spacing: 24) {
        addressCards
        ContentUnavailableView {
          Label("No emails to review", systemImage: "tray")
        } description: {
          Text(viewModel.emptyMessage)
        }
      }
      .padding(16)
    }
  }

  @ViewBuilder
  private var addressCards: some View {
    ForEach(viewModel.forwardingAddresses) { entry in
      ForwardCoachEmailsCard(
        address: entry.address,
        familyName: viewModel.forwardingAddresses.count > 1 ? entry.displayLabel : nil,
        linksToDrafts: false,
        onCopy: { viewModel.copyForwardingAddress(entry.address) }
      )
    }
  }

  @ViewBuilder
  private var draftList: some View {
    ScrollView {
      LazyVStack(spacing: 12) {
        addressCards
        ForEach(viewModel.drafts) { draft in
          InboundDraftCard(
            draft: draft,
            isPending: viewModel.pendingActionDraftIds.contains(draft.id),
            onConfirm: { viewModel.reviewDraft(draft) },
            onDiscard: { Task { await viewModel.discard(draft) } }
          )
        }
      }
      .padding(16)
    }
  }
}

#Preview {
  NavigationStack {
    InboundDraftsView()
  }
  .environment(AuthManager.shared)
  .environment(FamilyManager.shared)
}

#if DEBUG
extension InboundDraftsView {
  /// Test seam: the real screen around an injected view model (services mocked, no backend).
  init(viewModel: InboundDraftsViewModel) {
    self.init()
    _viewModel = State(initialValue: viewModel)
  }
}
#endif
