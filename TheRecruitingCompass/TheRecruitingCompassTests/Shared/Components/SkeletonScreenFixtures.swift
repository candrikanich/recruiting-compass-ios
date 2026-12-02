import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// The 14 list screens of #707, each built for real around an injected view model with mocked services.
/// Fixtures are demo data only (public repo).
extension SkeletonScreenTestCase {
  static let athleteId = ParentViewingAthleteFixture.athleteUserId
  static let familyId = ParentViewingAthleteFixture.familyUnitId
  static let now = "2026-11-01T00:00:00Z"

  func coaches(
    _ service: MockCoachesService, _ cache: MissingCache
  ) -> (CoachesListView, CoachesListViewModel) {
    let viewModel = CoachesListViewModel(coachesService: service, familyManager: family, authManager: mockAuth,
                                         cache: cache)
    return (CoachesListView(viewModel: viewModel), viewModel)
  }

  func schools(
    _ service: MockSchoolsService, _ cache: MissingCache
  ) -> (SchoolsListView, SchoolsListViewModel) {
    let viewModel = SchoolsListViewModel(
      schoolsService: service, familyManager: family, preferenceService: MockPreferenceService(),
      authManager: mockAuth, interactionsService: MockInteractionsService(), eventsService: MockEventsService(),
      coachesService: MockCoachesService(), offersService: MockOffersService(), cache: cache
    )
    return (SchoolsListView(viewModel: viewModel), viewModel)
  }

  func interactions(
    _ service: MockInteractionsService, _ cache: MissingCache
  ) -> (InteractionsListView, InteractionsListViewModel) {
    let viewModel = InteractionsListViewModel(interactionsService: service, familyManager: family,
                                              authManager: mockAuth, cache: cache)
    return (InteractionsListView(viewModel: viewModel), viewModel)
  }

  func events(
    _ service: MockEventsService, _ cache: MissingCache
  ) -> (EventsListView, EventsListViewModel) {
    let viewModel = EventsListViewModel(eventsService: service, familyManager: family, authManager: mockAuth,
                                        cache: cache)
    return (EventsListView(viewModel: viewModel), viewModel)
  }

  func deadlines(
    _ service: MockDeadlinesService, preferences: MockPreferenceService = MockPreferenceService()
  ) -> (DeadlinesListView, DeadlinesListViewModel) {
    let viewModel = DeadlinesListViewModel(service: service, familyManager: family, authManager: mockAuth,
                                           preferenceService: preferences)
    return (DeadlinesListView(viewModel: viewModel), viewModel)
  }

  func tasks(
    _ service: MockTasksService, _ cache: MissingCache
  ) -> (TasksListView, TasksListViewModel) {
    let viewModel = TasksListViewModel(tasksService: service, authManager: mockAuth, familyManager: family,
                                       cache: cache, preferenceService: MockPreferenceService())
    return (TasksListView(viewModel: viewModel, realtime: NoRealtime()), viewModel)
  }

  func offers(
    _ service: MockOffersService, _ cache: MissingCache
  ) -> (OffersListView, OffersListViewModel) {
    let viewModel = OffersListViewModel(offersService: service, familyManager: family, authManager: mockAuth,
                                        cache: cache)
    return (OffersListView(viewModel: viewModel), viewModel)
  }

  func documents(
    _ service: MockDocumentsService, _ cache: MissingCache
  ) -> (DocumentsListView, DocumentsListViewModel) {
    let viewModel = DocumentsListViewModel(documentsService: service, schoolsService: MockSchoolsService(),
                                           authManager: mockAuth, familyManager: family, cache: cache)
    return (DocumentsListView(viewModel: viewModel, realtime: NoRealtime()), viewModel)
  }

  func notifications(
    _ service: MockNotificationsService
  ) -> (NotificationsListView, NotificationsListViewModel) {
    let viewModel = NotificationsListViewModel(notificationsService: service, authManager: mockAuth,
                                               cache: InMemoryCache())
    return (NotificationsListView(viewModel: viewModel), viewModel)
  }

  func drafts(_ api: MockInboundDraftsAPIService) -> (InboundDraftsView, InboundDraftsViewModel) {
    let viewModel = InboundDraftsViewModel(apiService: api, authManager: mockAuth)
    return (InboundDraftsView(viewModel: viewModel), viewModel)
  }

  func suggestions(_ service: MockDashboardService) -> (SuggestionsListView, DashboardViewModel) {
    let viewModel = DashboardViewModel(
      authManager: mockAuth, dashboardService: service, taskStorage: MockQuickTaskStorage(), familyManager: family,
      preferenceService: MockPreferenceService(), deadlinesService: MockDeadlinesService(),
      videoLinksService: MockVideoLinksService(), schoolsService: MockSchoolsService()
    )
    return (SuggestionsListView(viewModel: viewModel), viewModel)
  }

  func activity(
    _ service: MockActivityFeedService, _ cache: MissingCache
  ) -> (ActivityFeedView, ActivityFeedViewModel) {
    let viewModel = ActivityFeedViewModel(activityService: service, familyManager: family, authManager: mockAuth,
                                          cache: cache, realtime: MockActivityRealtimeService())
    return (ActivityFeedView(viewModel: viewModel), viewModel)
  }

  func videoLinks(_ service: MockVideoLinksService) -> (VideoLinksEditorView, VideoLinksEditorViewModel) {
    let viewModel = VideoLinksEditorViewModel(service: service, athleteUserId: Self.athleteId,
                                              familyUnitId: Self.familyId, isReadOnly: false)
    return (VideoLinksEditorView(viewModel: viewModel), viewModel)
  }

  func templates(
    _ service: MockCommunicationTemplatesService
  ) -> (CommunicationTemplatesView, CommunicationTemplatesViewModel) {
    let viewModel = CommunicationTemplatesViewModel(service: service)
    return (CommunicationTemplatesView(viewModel: viewModel), viewModel)
  }
}
