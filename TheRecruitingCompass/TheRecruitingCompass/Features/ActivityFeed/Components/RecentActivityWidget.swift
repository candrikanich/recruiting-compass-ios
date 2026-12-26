import SwiftUI

struct RecentActivityWidget: View {
  @State private var viewModel: ActivityFeedViewModel
  /// False when a caller handed in a ready feed (the Debug gallery): nothing may fetch or subscribe then.
  private let managesFeed: Bool
  /// A feed that has not started loading looks empty; showing that would hide the card and flash it back in.
  @State private var hasStartedLoading = false
  @Environment(\.scenePhase) private var scenePhase
  @Environment(FamilyManager.self) private var familyManager
  /// Reports whether the feed is empty (true), has entries (false) or is still loading or failed (nil). The
  /// dashboard uses it for its unlock hint; an empty feed renders nothing here but stays mounted so it can refill.
  var onEmptyChange: ((Bool?) -> Void)?

  init(onEmptyChange: ((Bool?) -> Void)? = nil, feed: ActivityFeedViewModel? = nil) {
    self.onEmptyChange = onEmptyChange
    _viewModel = State(initialValue: feed ?? ActivityFeedViewModel())
    managesFeed = feed == nil
  }

  private var presentation: ActivityFeedViewModel.Presentation {
    managesFeed && !hasStartedLoading ? .loading : viewModel.presentation
  }

  private var emptiness: Bool? { presentation.reportedEmptiness }

  var body: some View {
    Group {
      if presentation == .empty {
        // Zero-size but mounted: lifecycle modifiers need a view to attach to, and the feed must keep listening.
        Color.clear.frame(width: 0, height: 0).accessibilityHidden(true)
      } else {
        card
      }
    }
    .task {
      guard managesFeed else { return }
      hasStartedLoading = true
      await viewModel.loadAndSubscribe()
    }
    .onChange(of: emptiness, initial: true) { _, newValue in
      onEmptyChange?(newValue)
    }
    .onChange(of: familyManager.familyUnitId) { _, _ in
      guard managesFeed else { return }
      Task { await viewModel.familyDidChange() }
    }
    .onDisappear {
      guard managesFeed else { return }
      Task { await viewModel.tearDownRealtime() }
    }
    .onChange(of: scenePhase) { _, newValue in
      guard managesFeed else { return }
      if newValue == .active {
        Task { await viewModel.loadAndSubscribe() }
      } else if newValue == .background {
        Task { await viewModel.tearDownRealtime() }
      }
    }
  }

  @ViewBuilder
  private var card: some View {
    VStack(alignment: .leading, spacing: 12) {
      // Header
      HStack {
        Text("Recent activity")
          .font(.brand(.headline))
          .accessibilityAddTraits(.isHeader)

        Spacer()

        Button {
          Task { await viewModel.refresh() }
        } label: {
          Image(systemName: "arrow.clockwise")
            .font(.brand(.subheadline))
            .foregroundStyle(Color.accentPrimary)
        }
        .frame(minWidth: 44, minHeight: 44)
        .accessibilityLabel(refreshAccessibilityLabel)
        .accessibilityIdentifier("recent-activity-refresh")
      }

      Divider()

      switch presentation {
      case .loading:
        ProgressView()
          .frame(maxWidth: .infinity, alignment: .center)
          .padding(.vertical, 16)
      case .failed(let message):
        VStack(spacing: 8) {
          Text(message)
            .font(.brand(.caption))
            .foregroundStyle(Color.secondaryText)
            .multilineTextAlignment(.center)
          Button("Try again") {
            Task { await viewModel.refresh() }
          }
          .font(.brand(.caption))
          .frame(minWidth: 44, minHeight: 44)
          .accessibilityIdentifier("recent-activity-retry")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recent-activity-error-state")
      case .empty:
        EmptyView()
      case .content:
        VStack(spacing: 8) {
          ForEach(viewModel.recentActivities) { event in
            if event.isClickable {
              NavigationLink(value: ActivityDestination(event: event)) {
                ActivityEventItem(
                  event: event, compact: true, actorLabel: viewModel.actorLabel(for: event))
              }
              .buttonStyle(.plain)
            } else {
              ActivityEventItem(
                  event: event, compact: true, actorLabel: viewModel.actorLabel(for: event))
            }
          }
        }

        // "View All" link
        NavigationLink(value: ActivityFeedDestination.fullPage) {
          HStack(spacing: 4) {
            Text("View all activity")
              .font(.brand(.caption))
            Image(systemName: "chevron.right")
              .font(.brand(.caption))
              .accessibilityHidden(true)
          }
          .foregroundStyle(Color.accentPrimary)
        }
        .frame(minWidth: 44, minHeight: 44)
        .accessibilityLabel(viewAllAccessibilityLabel)
        .accessibilityHint(viewAllAccessibilityHint)
        .accessibilityIdentifier("recent-activity-view-all")
      }
    }
    .padding()
    .background(Color.Surface.card)
    .clipShape(.rect(cornerRadius: 12))
    .brandShadowSm()
    .accessibilityIdentifier("recent-activity-widget")
  }

  // MARK: - Accessibility

  var refreshAccessibilityLabel: String { String(localized: "Refresh activities") }
  var viewAllAccessibilityLabel: String { String(localized: "View all activity") }
  var viewAllAccessibilityHint: String { "Opens the full activity history page" }
}

#Preview {
  NavigationStack {
    RecentActivityWidget()
      .padding()
  }
}

extension ActivityFeedViewModel.Presentation {
  /// What the dashboard may conclude from the feed: empty (true), has entries (false), or not known yet because
  /// it is loading or failed (nil). A failed feed is never reported as empty, so it is never hidden.
  var reportedEmptiness: Bool? {
    switch self {
    case .empty: return true
    case .content: return false
    case .loading, .failed: return nil
    }
  }
}
