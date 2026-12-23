import SwiftUI

/// What was shared from other apps and is waiting for review. Reached from the More row and the Home card.
struct SharedItemsView: View {
  var inbox: SharedItemsInbox = .shared
  var makeReview: @MainActor (SharedItem, SharedItemsInbox) -> SharedItemReviewViewModel = {
    SharedItemReviewViewModel(item: $0, inbox: $1)
  }
  @State private var itemToDiscard: SharedItem?
  @State private var reviewing: SharedItemReviewViewModel?

  var body: some View {
    content
      .navigationTitle("Shared items")
      .navigationBarTitleDisplayMode(.inline)
      .onAppear { inbox.reload() }
      .refreshable { inbox.reload() }
      .confirmationDialog(
        "Discard this item?", isPresented: isConfirmingDiscard, titleVisibility: .visible, presenting: itemToDiscard
      ) { item in
        Button("Discard", role: .destructive) { inbox.discard(item) }
        Button("Cancel", role: .cancel) {}
      } message: { item in
        Text("\(item.title) will be deleted from this device.")
      }
      .sheet(item: $reviewing) { SharedItemReviewSheet(viewModel: $0) }
      .toast(isShowing: isShowingError, message: Bindable(inbox).errorText, type: .error, duration: 4.0)
      .accessibilityIdentifier("shared_items_list")
      .featureGated(.shareInbox)
  }

  private var isConfirmingDiscard: Binding<Bool> {
    Binding(get: { itemToDiscard != nil }, set: { if !$0 { itemToDiscard = nil } })
  }

  private var isShowingError: Binding<Bool> {
    Binding(get: { inbox.errorText != nil }, set: { if !$0 { inbox.errorText = nil } })
  }

  @ViewBuilder
  private var content: some View {
    if inbox.items.isEmpty {
      ContentUnavailableView {
        Label("Nothing to review", systemImage: "square.and.arrow.down")
      } description: {
        Text("In Safari or another app, tap Share and choose Recruiting Compass. Camp pages, video links, and PDFs show up here.")
      }
    } else {
      ScrollView {
        LazyVStack(spacing: 12) {
          ForEach(inbox.items) { item in
            SharedItemCard(
              item: item,
              onReview: { reviewing = makeReview(item, inbox) },
              onDiscard: { itemToDiscard = item }
            )
          }
        }
        .padding(16)
      }
    }
  }
}

private struct SharedItemCard: View {
  let item: SharedItem
  let onReview: () -> Void
  let onDiscard: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      VStack(alignment: .leading, spacing: 2) {
        Label(item.kind.label, systemImage: item.kind.icon)
          .font(.brand(.caption, weight: .medium))
          .foregroundStyle(.secondary)
        Text(item.title)
          .font(.brand(.subheadline, weight: .semibold))
        if let host = item.url?.host() {
          Text(host)
            .font(.brand(.caption))
            .foregroundStyle(.secondary)
        }
        Text("Shared \(item.createdAt, format: .dateTime.month().day())")
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
      }
      .accessibilityElement(children: .combine)

      ViewThatFits(in: .horizontal) {
        HStack(spacing: 12) { buttons }
        VStack(alignment: .leading, spacing: 8) { buttons }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(16)
    .background(Color.Surface.card)
    .clipShape(.rect(cornerRadius: 12))
    .brandShadowSm()
  }

  @ViewBuilder
  private var buttons: some View {
    if item.kind.isReviewable {
      Button("Review", action: onReview)
        .buttonStyle(.borderedProminent)
        // A frame outside the button adds space, not tap area.
        .controlSize(.large)
        .accessibilityLabel("Review \(item.title)")
    }
    Button("Discard", action: onDiscard)
      .buttonStyle(.bordered)
      .controlSize(.large)
      .accessibilityLabel("Discard \(item.title)")
  }
}

extension SharedItem.Kind {
  /// Events get their form in the next step of the plan (planning/2026-12-22-share-extension-plan.md).
  var isReviewable: Bool { self != .event }

  var label: String {
    switch self {
    case .event: return String(localized: "Event")
    case .video: return String(localized: "Video link")
    case .document: return String(localized: "Document")
    }
  }

  var icon: String {
    switch self {
    case .event: return "calendar"
    case .video: return "play.rectangle"
    case .document: return "doc"
    }
  }
}
