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
    case .calendar(let filter):
      CalendarView(filter: filter)
    case .eventDetail(let eventId):
      EventDetailView(eventId: eventId)
    case .offerDetail(let offerId):
      OfferDetailView(offerId: offerId)
    case .familyManagement:
      FamilyManagementView()
    case .playerDetailsInbox:
      PlayerDetailsInboxDestination()
    case .recommendationLetters:
      RecommendationLettersView()
    case .parentPlaybook:
      ParentPlaybookView()
    case .communicationTemplates:
      CommunicationTemplatesView()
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
    case .timeline:
      RecruitingTimelineView()
    case .calendar:
      CalendarView()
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
    case .sharedItems:
      SharedItemsView()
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

/// Player details on its Inbox tab for the active athlete: where a `profile_contact` notification lands.
struct PlayerDetailsInboxDestination: View {
  @Environment(AuthManager.self) private var authManager
  @Environment(FamilyManager.self) private var familyManager

  var body: some View {
    PlayerDetailsView(
      preferenceService: PreferenceServiceImpl(supabaseManager: .shared),
      userRole: authManager.user?.role ?? .player,
      targetUserId: PublicProfileTarget.userId(
        user: authManager.user, selectedAthleteUserId: familyManager.selectedAthlete?.userId),
      initialTab: .inbox
    )
    .id(familyManager.selectedAthleteId)
  }
}
