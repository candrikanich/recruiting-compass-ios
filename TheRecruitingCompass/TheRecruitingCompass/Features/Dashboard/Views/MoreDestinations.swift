import SwiftUI

/// The screen for each More-menu push. Shared by the iPhone More tab and the iPad sidebar so both
/// idioms open the same view for the same destination.
struct MorePathDestination: View {
  let morePath: MorePath
  let notificationsViewModel: NotificationsListViewModel

  var body: some View {
    switch morePath {
    case .section(let section):
      MoreSectionDestination(section: section, notificationsViewModel: notificationsViewModel)
    case .eventDetail(let eventId):
      EventDetailView(eventId: eventId)
    case .interactionDetail(let interactionId):
      InteractionDetailDestination(interactionId: interactionId)
    case .offerDetail(let offerId):
      OfferDetailView(offerId: offerId)
    case .familyManagement:
      FamilyManagementView()
    case .helpSection(let slug):
      HelpSectionDetailView(section: HelpSection(slug: slug) ?? .gettingStarted)
    }
  }
}

struct MoreSectionDestination: View {
  let section: MoreMenuSection
  let notificationsViewModel: NotificationsListViewModel
  @Environment(AuthManager.self) private var authManager
  @Environment(FamilyManager.self) private var familyManager

  var body: some View {
    switch section {
    case .interactions:
      InteractionsListView.embedded()
    case .timeline:
      RecruitingTimelineView()
    case .events:
      EventsListView()
    case .deadlines:
      DeadlinesListView()
    case .documents:
      DocumentsListView()
    case .offers:
      OffersListView()
    case .performance:
      PerformanceDashboardView()
    case .analytics:
      AnalyticsDashboardView()
    case .activity:
      ActivityFeedView()
        .activityNavigation()
    case .inboundDrafts:
      InboundDraftsView()
    case .helpCenter:
      HelpCenterView()
    case .publicProfile:
      PublicTab(targetUserId: PublicProfileTarget.userId(
        user: authManager.user, selectedAthleteUserId: familyManager.selectedAthlete?.userId))
        .id(familyManager.selectedAthleteId)
        .navigationTitle("Public profile")
        .navigationBarTitleDisplayMode(.inline)
    case .notifications:
      NotificationsListView(viewModel: notificationsViewModel)
    case .settings:
      SettingsView()
    }
  }
}

/// An interaction opened from a push tap on phone widths, where Interactions lives in the More stack.
private struct InteractionDetailDestination: View {
  let interactionId: String
  @Environment(FamilyManager.self) private var familyManager

  var body: some View {
    if let familyUnitId = familyManager.resolvedFamilyUnitId {
      InteractionDetailView(
        interactionId: interactionId,
        familyUnitId: familyUnitId,
        interactionsService: InteractionsServiceImpl(supabaseManager: .shared))
    } else {
      ContentUnavailableView("Sign in required", systemImage: "person.crop.circle.badge.xmark")
    }
  }
}
