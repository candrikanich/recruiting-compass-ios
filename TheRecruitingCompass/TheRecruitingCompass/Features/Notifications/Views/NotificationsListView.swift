import SwiftUI

struct NotificationsListView: View {
  @State private var viewModel: NotificationsListViewModel
  @Environment(AuthManager.self) private var authManager
  @Environment(FamilyManager.self) private var familyManager
  @Environment(FeatureFlagStore.self) private var featureFlags: FeatureFlagStore?

  @State private var showDeleteAlert = false
  @State private var showClearReadAlert = false
  @State private var pendingDeleteId: String?

  init(viewModel: NotificationsListViewModel) {
    self._viewModel = State(initialValue: viewModel)
  }

  var body: some View {
    VStack(spacing: 0) {
        NotificationBulkActions(
          hasUnread: viewModel.hasUnread,
          hasRead: viewModel.hasRead,
          onMarkAllRead: {
            Task { await viewModel.markAllAsRead() }
          },
          onClearRead: {
            showClearReadAlert = true
          }
        )

        NotificationFilterChips(
          selectedType: $viewModel.selectedTypeFilter,
          onFilterChanged: { _ in }
        )

        if let errorMessage = viewModel.errorMessage {
          ErrorBanner(message: errorMessage) { viewModel.errorMessage = nil }
            .padding(.horizontal)
        }

        if viewModel.isLoading && viewModel.notifications.isEmpty {
          SkeletonListView(label: String(localized: "Loading notifications"))
        } else if viewModel.filteredNotifications.isEmpty {
          ScrollView {
            NotificationEmptyState()
              .frame(maxWidth: .infinity)
          }
          .refreshable {
            await viewModel.refresh()
          }
        } else {
          ScrollView {
            LazyVStack(spacing: 12) {
              ForEach(viewModel.filteredNotifications) { notification in
                NotificationCard(
                  notification: notification,
                  onTap: {
                    Task { await viewModel.handleNotificationTap(notification, flags: featureFlags) }
                  },
                  onMarkRead: {
                    Task { await viewModel.markAsRead(id: notification.id) }
                  },
                  onDelete: {
                    pendingDeleteId = notification.id
                    showDeleteAlert = true
                  }
                )
                .equatable()
              }
            }
            .padding()
          }
          .refreshable {
            await viewModel.refresh()
          }
        }
      }
      .navigationTitle("Notifications")
      .navigationBarTitleDisplayMode(.inline)
      .searchable(text: $viewModel.searchText, prompt: "Search notifications")
      .navigationDestination(item: $viewModel.selectedDestination) { destination in
        destinationView(for: destination)
      }
      .task {
        await viewModel.fetchNotifications()
      }
      .alert("Delete notification", isPresented: $showDeleteAlert) {
        Button("Cancel", role: .cancel) {
          pendingDeleteId = nil
        }
        Button("Delete", role: .destructive) {
          if let id = pendingDeleteId {
            Task { await viewModel.deleteNotification(id: id) }
            pendingDeleteId = nil
          }
        }
      } message: {
        Text("Are you sure you want to delete this notification?")
      }
      .alert("Clear read notifications", isPresented: $showClearReadAlert) {
        Button("Cancel", role: .cancel) {}
        Button("Clear", role: .destructive) {
          Task { await viewModel.deleteAllRead() }
        }
      } message: {
        Text("Are you sure you want to remove all read notifications?")
      }
  }

  @ViewBuilder
  private func destinationView(for destination: NotificationDestination) -> some View {
    switch destination {
    case .coachDetail(let id):
      CoachDetailView(coachId: id)

    case .schoolDetail(let id):
      SchoolDetailView(schoolId: id)

    case .interactionDetail(let id):
      if let familyUnitId = familyManager.familyUnitId {
        InteractionDetailView(interactionId: id, familyUnitId: familyUnitId)
      } else {
        Text("Unable to load interaction details")
          .foregroundStyle(.secondary)
      }

    case .offerDetail(let id):
      OfferDetailView(offerId: id)

    case .eventDetail(let id):
      EventDetailView(eventId: id)

    case .inboundDraftsList:
      InboundDraftsView()

    case .familyManagement:
      FamilyManagementView()

    case .profileContacts:
      PublicTab(targetUserId: PublicProfileTarget.userId(
        user: authManager.user, selectedAthleteUserId: familyManager.selectedAthlete?.userId))
        .navigationTitle("Public profile")
        .navigationBarTitleDisplayMode(.inline)

    case .notificationsList:
      EmptyView()
    }
  }
}
