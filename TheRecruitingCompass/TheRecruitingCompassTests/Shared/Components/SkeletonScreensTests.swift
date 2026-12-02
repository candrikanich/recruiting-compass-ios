import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// The 14 list screens of #707, rendered for real (view model injected, services mocked) and read through
/// `VoiceOverProbe`.
///
/// Cold load: the first fetch is held, so each screen must show its skeleton: one "Loading <thing>" element.
/// Refresh: with rows on screen and a reload held, the rows stay and the skeleton does not appear.
/// These check behaviour, not source text, so a dead branch, a flag, `.hidden()`, an `EmptyView` or a wrong
/// loading condition fails here however it is spelled.
final class SkeletonScreensTests: SkeletonScreenTestCase {
  private static let athleteId = ParentViewingAthleteFixture.athleteUserId
  private static let familyId = ParentViewingAthleteFixture.familyUnitId
  private static let now = "2026-11-01T00:00:00Z"

  // MARK: - Coaches

  private func coaches(
    _ service: MockCoachesService, _ cache: MissingCache
  ) -> (CoachesListView, CoachesListViewModel) {
    let viewModel = CoachesListViewModel(coachesService: service, familyManager: family, authManager: mockAuth,
                                         cache: cache)
    return (CoachesListView(viewModel: viewModel), viewModel)
  }

  func test_coaches_coldLoad_showsSkeleton() async {
    let gate = makeGate()
    await assertColdLoadShowsSkeleton(coaches(MockCoachesService(), MissingCache(gate: gate)).0,
                                      label: "Loading coaches", gate: gate)
  }

  func test_coaches_refresh_keepsRows() async {
    let service = MockCoachesService()
    service.stubbedSchools = [.mock(id: "test-school", name: "Demo State")]
    service.stubbedCoaches = [.mock(id: "c1", firstName: "Jordan", lastName: "Demo")]
    let cache = MissingCache()
    let (screen, viewModel) = coaches(service, cache)
    let gate = makeGate()
    await assertRefreshKeepsRows(screen, label: "Loading coaches", row: "Jordan", gate: gate,
                                 isLoading: { viewModel.isLoading }, arm: { cache.gate = gate },
                                 refresh: { await viewModel.loadCoaches() })
  }

  // MARK: - Schools

  private func schools(
    _ service: MockSchoolsService, _ cache: MissingCache
  ) -> (SchoolsListView, SchoolsListViewModel) {
    let viewModel = SchoolsListViewModel(
      schoolsService: service, familyManager: family, preferenceService: MockPreferenceService(),
      authManager: mockAuth, interactionsService: MockInteractionsService(), eventsService: MockEventsService(),
      coachesService: MockCoachesService(), offersService: MockOffersService(), cache: cache
    )
    return (SchoolsListView(viewModel: viewModel), viewModel)
  }

  func test_schools_coldLoad_showsSkeleton() async {
    let gate = makeGate()
    await assertColdLoadShowsSkeleton(schools(MockSchoolsService(), MissingCache(gate: gate)).0,
                                      label: "Loading schools", gate: gate)
  }

  func test_schools_refresh_keepsRows() async {
    let service = MockSchoolsService()
    service.stubbedSchools = [.mock(id: "s1", name: "Demo State University")]
    let cache = MissingCache()
    let (screen, viewModel) = schools(service, cache)
    let gate = makeGate()
    await assertRefreshKeepsRows(screen, label: "Loading schools", row: "Demo State University", gate: gate,
                                 isLoading: { viewModel.isLoading }, arm: { cache.gate = gate },
                                 refresh: { await viewModel.loadSchools() })
  }

  // MARK: - Interactions

  private func interactions(
    _ service: MockInteractionsService, _ cache: MissingCache
  ) -> (InteractionsListView, InteractionsListViewModel) {
    let viewModel = InteractionsListViewModel(interactionsService: service, familyManager: family,
                                              authManager: mockAuth, cache: cache)
    return (InteractionsListView(viewModel: viewModel), viewModel)
  }

  func test_interactions_coldLoad_showsSkeleton() async {
    let gate = makeGate()
    await assertColdLoadShowsSkeleton(interactions(MockInteractionsService(), MissingCache(gate: gate)).0,
                                      label: "Loading interactions", gate: gate)
  }

  func test_interactions_refresh_keepsRows() async {
    let service = MockInteractionsService()
    service.mockSchools = [.mock(id: "s1", name: "Demo State")]
    service.mockInteractions = [Interaction(
      id: "i1", type: .email, direction: .outbound, schoolId: "s1", coachId: nil, subject: "Demo follow-up",
      content: "Demo content", sentiment: nil, occurredAt: Self.now, loggedBy: Self.athleteId, attachments: [],
      familyUnitId: Self.familyId, createdAt: Self.now, updatedAt: Self.now
    )]
    let cache = MissingCache()
    let (screen, viewModel) = interactions(service, cache)
    let gate = makeGate()
    await assertRefreshKeepsRows(screen, label: "Loading interactions", row: "Demo follow-up", gate: gate,
                                 isLoading: { viewModel.isLoading }, arm: { cache.gate = gate },
                                 refresh: { await viewModel.loadInteractions() })
  }

  // MARK: - Events

  private func events(
    _ service: MockEventsService, _ cache: MissingCache
  ) -> (EventsListView, EventsListViewModel) {
    let viewModel = EventsListViewModel(eventsService: service, familyManager: family, authManager: mockAuth,
                                        cache: cache)
    return (EventsListView(viewModel: viewModel), viewModel)
  }

  func test_events_coldLoad_showsSkeleton() async {
    let gate = makeGate()
    await assertColdLoadShowsSkeleton(events(MockEventsService(), MissingCache(gate: gate)).0,
                                      label: "Loading events", gate: gate)
  }

  func test_events_refresh_keepsRows() async {
    let service = MockEventsService()
    service.stubbedEvents = [FullEvent(
      id: "e1", name: "Demo Showcase", type: "showcase", schoolId: nil, location: nil, address: nil,
      city: nil, state: nil, startDate: "2027-03-01", startTime: nil, endDate: nil, endTime: nil,
      checkinTime: nil, url: nil, description: nil, eventSource: nil, cost: nil,
      registered: false, attended: false, performanceNotes: nil, userId: Self.athleteId,
      createdAt: Self.now, coachesPresent: nil, updatedAt: Self.now
    )]
    let cache = MissingCache()
    let (screen, viewModel) = events(service, cache)
    let gate = makeGate()
    // The calendar sits above the list, so the loaded content VoiceOver reaches first is the stats header.
    await assertRefreshKeepsRows(screen, label: "Loading events", row: "1 total event", gate: gate,
                                 isLoading: { viewModel.isLoading }, arm: { cache.gate = gate },
                                 refresh: { await viewModel.loadEvents() })
  }

  // MARK: - Deadlines

  private func deadlines(_ service: MockDeadlinesService) -> (DeadlinesListView, DeadlinesListViewModel) {
    let viewModel = DeadlinesListViewModel(service: service, familyManager: family, authManager: mockAuth,
                                           preferenceService: MockPreferenceService())
    return (DeadlinesListView(viewModel: viewModel), viewModel)
  }

  func test_deadlines_coldLoad_showsSkeleton() async {
    let service = MockDeadlinesService()
    let gate = makeGate()
    service.fetchGate = gate
    await assertColdLoadShowsSkeleton(deadlines(service).0, label: "Loading deadlines", gate: gate)
  }

  func test_deadlines_refresh_keepsRows() async {
    let service = MockDeadlinesService()
    service.deadlines = [Deadline(
      id: "d1", userId: Self.athleteId, familyUnitId: Self.familyId, label: "Demo application",
      deadlineDate: "2027-01-15", category: .application, schoolId: nil, createdAt: nil, updatedAt: nil
    )]
    let (screen, viewModel) = deadlines(service)
    let gate = makeGate()
    await assertRefreshKeepsRows(screen, label: "Loading deadlines", row: "Demo application", gate: gate,
                                 isLoading: { viewModel.isLoading }, arm: { service.fetchGate = gate },
                                 refresh: { await viewModel.loadDeadlines() })
  }

  // MARK: - Tasks

  private func tasks(
    _ service: MockTasksService, _ cache: MissingCache
  ) -> (TasksListView, TasksListViewModel) {
    let viewModel = TasksListViewModel(tasksService: service, authManager: mockAuth, familyManager: family,
                                       cache: cache, preferenceService: MockPreferenceService())
    return (TasksListView(viewModel: viewModel, realtime: NoRealtime()), viewModel)
  }

  func test_tasks_coldLoad_showsSkeleton() async {
    let gate = makeGate()
    await assertColdLoadShowsSkeleton(tasks(MockTasksService(), MissingCache(gate: gate)).0,
                                      label: "Loading tasks", gate: gate)
  }

  func test_tasks_refresh_keepsRows() async {
    let service = MockTasksService()
    service.stubbedTasks = [TaskWithStatus(
      id: "t1", title: "Demo transcript request", gradeLevel: 10, category: "academic", required: true,
      deadlineDate: nil, athleteTask: nil, hasIncompletePrerequisites: false
    )]
    let cache = MissingCache()
    let (screen, viewModel) = tasks(service, cache)
    let gate = makeGate()
    await assertRefreshKeepsRows(screen, label: "Loading tasks", row: "Demo transcript request", gate: gate,
                                 isLoading: { viewModel.isLoading }, arm: { cache.gate = gate },
                                 refresh: { await viewModel.refresh() })
  }

  // MARK: - Offers

  private func offers(
    _ service: MockOffersService, _ cache: MissingCache
  ) -> (OffersListView, OffersListViewModel) {
    let viewModel = OffersListViewModel(offersService: service, familyManager: family, authManager: mockAuth,
                                        cache: cache)
    return (OffersListView(viewModel: viewModel), viewModel)
  }

  func test_offers_coldLoad_showsSkeleton() async {
    let gate = makeGate()
    await assertColdLoadShowsSkeleton(offers(MockOffersService(), MissingCache(gate: gate)).0,
                                      label: "Loading offers", gate: gate)
  }

  func test_offers_refresh_keepsRows() async {
    let service = MockOffersService()
    service.stubbedSchools = [.mock(id: "s1", name: "Demo State")]
    service.stubbedOffers = [makeTestOffer(schoolId: "s1")]
    let cache = MissingCache()
    let (screen, viewModel) = offers(service, cache)
    let gate = makeGate()
    await assertRefreshKeepsRows(screen, label: "Loading offers", row: "Demo State", gate: gate,
                                 isLoading: { viewModel.isLoading }, arm: { cache.gate = gate },
                                 refresh: { await viewModel.loadOffers() })
  }

  // MARK: - Documents

  private func documents(
    _ service: MockDocumentsService, _ cache: MissingCache
  ) -> (DocumentsListView, DocumentsListViewModel) {
    let viewModel = DocumentsListViewModel(documentsService: service, schoolsService: MockSchoolsService(),
                                           authManager: mockAuth, familyManager: family, cache: cache)
    return (DocumentsListView(viewModel: viewModel, realtime: NoRealtime()), viewModel)
  }

  func test_documents_coldLoad_showsSkeleton() async {
    let gate = makeGate()
    await assertColdLoadShowsSkeleton(documents(MockDocumentsService(), MissingCache(gate: gate)).0,
                                      label: "Loading documents", gate: gate)
  }

  func test_documents_refresh_keepsRows() async {
    let service = MockDocumentsService()
    service.stubbedDocuments = [.mock(title: "Demo highlight reel")]
    let cache = MissingCache()
    let (screen, viewModel) = documents(service, cache)
    let gate = makeGate()
    await assertRefreshKeepsRows(screen, label: "Loading documents", row: "Demo highlight reel", gate: gate,
                                 isLoading: { viewModel.isLoading }, arm: { cache.gate = gate },
                                 refresh: { await viewModel.loadDocuments() })
  }

  // MARK: - Notifications

  private func notifications(
    _ service: MockNotificationsService
  ) -> (NotificationsListView, NotificationsListViewModel) {
    let viewModel = NotificationsListViewModel(notificationsService: service, authManager: mockAuth,
                                               cache: InMemoryCache())
    return (NotificationsListView(viewModel: viewModel), viewModel)
  }

  func test_notifications_coldLoad_showsSkeleton() async {
    let service = MockNotificationsService()
    let gate = makeGate()
    service.fetchGate = gate
    await assertColdLoadShowsSkeleton(notifications(service).0, label: "Loading notifications", gate: gate)
  }

  /// The view model only raises `isLoading` when the list is empty, so a refresh is never flagged as loading.
  func test_notifications_refresh_keepsRows() async {
    let service = MockNotificationsService()
    service.mockNotifications = [AppNotification(
      id: "n1", userId: Self.athleteId, type: .followUpReminder, title: "Demo reminder", message: "Demo message",
      priority: .normal, readAt: nil, scheduledFor: Self.now, sentAt: Self.now, emailSent: nil,
      emailSentAt: nil, actionUrl: nil, relatedEntityType: nil, relatedEntityId: nil, relatedSchoolId: nil,
      relatedCoachId: nil, relatedOfferId: nil, relatedEventId: nil, createdAt: Self.now, updatedAt: Self.now
    )]
    let (screen, viewModel) = notifications(service)
    let gate = makeGate()
    await assertRefreshKeepsRows(screen, label: "Loading notifications", row: "Demo reminder", gate: gate,
                                 isLoading: nil, arm: { service.fetchGate = gate },
                                 refresh: { await viewModel.refresh() })
  }

  // MARK: - Coach email drafts

  private func drafts(_ api: MockInboundDraftsAPIService) -> (InboundDraftsView, InboundDraftsViewModel) {
    let viewModel = InboundDraftsViewModel(apiService: api, authManager: mockAuth)
    return (InboundDraftsView(viewModel: viewModel), viewModel)
  }

  func test_drafts_coldLoad_showsSkeleton() async {
    let api = MockInboundDraftsAPIService()
    let gate = makeGate()
    api.fetchGate = gate
    await assertColdLoadShowsSkeleton(drafts(api).0, label: "Loading drafts", gate: gate)
  }

  func test_drafts_refresh_keepsRows() async {
    let api = MockInboundDraftsAPIService()
    api.draftsToReturn = [InboundEmailDraft(
      id: "d1", familyUnitId: Self.familyId, rawEmailId: nil, matchedCoachId: nil, matchedSchoolId: nil,
      senderName: "Coach Demo", senderEmail: "coach@example.edu", subject: "Demo game recap", bodyText: "Body",
      occurredAt: Self.now, status: "pending", confirmedInteractionId: nil, createdAt: Self.now
    )]
    let (screen, viewModel) = drafts(api)
    let gate = makeGate()
    await assertRefreshKeepsRows(screen, label: "Loading drafts", row: "Demo game recap", gate: gate,
                                 isLoading: { viewModel.isLoading }, arm: { api.fetchGate = gate },
                                 refresh: { await viewModel.loadDrafts() })
  }

  // MARK: - Action items (suggestions are loaded by the dashboard, not on appear)

  private func suggestions(_ service: MockDashboardService) -> (SuggestionsListView, DashboardViewModel) {
    let viewModel = DashboardViewModel(
      authManager: mockAuth, dashboardService: service, taskStorage: MockQuickTaskStorage(), familyManager: family,
      preferenceService: MockPreferenceService(), deadlinesService: MockDeadlinesService(),
      videoLinksService: MockVideoLinksService(), schoolsService: MockSchoolsService()
    )
    return (SuggestionsListView(viewModel: viewModel), viewModel)
  }

  func test_suggestions_coldLoad_showsSkeleton() async {
    let service = MockDashboardService()
    let gate = makeGate()
    service.fetchGate = gate
    let (screen, viewModel) = suggestions(service)
    await assertColdLoadShowsSkeleton(screen, label: "Loading action items", gate: gate,
                                      start: { await viewModel.fetchSuggestions() })
  }

  func test_suggestions_refresh_keepsRows() async {
    let service = MockDashboardService()
    service.stubbedSuggestions = [Suggestion(
      id: "s1", ruleType: "demo-rule", message: "Demo action item", urgency: .medium, actionType: nil,
      relatedSchoolId: nil, dismissed: false, completed: false, pendingSurface: nil, surfacedAt: Self.now
    )]
    let (screen, viewModel) = suggestions(service)
    let gate = makeGate()
    await assertRefreshKeepsRows(screen, label: "Loading action items", row: "Demo action item", gate: gate,
                                 isLoading: { viewModel.isSuggestionsLoading },
                                 load: { await viewModel.fetchSuggestions() }, arm: { service.fetchGate = gate },
                                 refresh: { await viewModel.fetchSuggestions() })
  }

  // MARK: - Activity

  private func activity(
    _ service: MockActivityFeedService, _ cache: MissingCache
  ) -> (ActivityFeedView, ActivityFeedViewModel) {
    let viewModel = ActivityFeedViewModel(activityService: service, familyManager: family, authManager: mockAuth,
                                          cache: cache, realtime: MockActivityRealtimeService())
    return (ActivityFeedView(viewModel: viewModel), viewModel)
  }

  func test_activity_coldLoad_showsSkeleton() async {
    let gate = makeGate()
    await assertColdLoadShowsSkeleton(activity(MockActivityFeedService(), MissingCache(gate: gate)).0,
                                      label: "Loading activity", gate: gate)
  }

  /// Pull-to-refresh bypasses the cache, so the gate sits in front of the interactions fetch instead.
  func test_activity_refresh_keepsRows() async {
    let service = MockActivityFeedService()
    service.mockSchoolNames = ["s1": "Demo State"]
    service.mockInteractions = [Interaction(
      id: "i1", type: .email, direction: .outbound, schoolId: "s1", coachId: nil, subject: "Demo follow-up",
      content: nil, sentiment: nil, occurredAt: Self.now, loggedBy: Self.athleteId, attachments: [],
      familyUnitId: Self.familyId, createdAt: Self.now, updatedAt: Self.now
    )]
    let (screen, viewModel) = activity(service, MissingCache())
    let gate = makeGate()
    await assertRefreshKeepsRows(screen, label: "Loading activity", row: "Demo State", gate: gate,
                                 isLoading: { viewModel.isLoading },
                                 arm: { service.beforeFetchInteractions = { _ in await gate.wait() } },
                                 refresh: { await viewModel.refresh() })
  }

  // MARK: - Video links

  private func videoLinks(_ service: MockVideoLinksService) -> (VideoLinksEditorView, VideoLinksEditorViewModel) {
    let viewModel = VideoLinksEditorViewModel(service: service, athleteUserId: Self.athleteId,
                                              familyUnitId: Self.familyId, isReadOnly: false)
    return (VideoLinksEditorView(viewModel: viewModel), viewModel)
  }

  func test_videoLinks_coldLoad_showsSkeleton() async {
    let service = MockVideoLinksService()
    let gate = makeGate()
    service.fetchGate = gate
    await assertColdLoadShowsSkeleton(videoLinks(service).0, label: "Loading video links", gate: gate)
  }

  func test_videoLinks_refresh_keepsRows() async {
    let service = MockVideoLinksService()
    service.links = [VideoLink(
      id: "v1", userId: Self.athleteId, familyUnitId: Self.familyId, platform: .hudl,
      url: "https://hudl.com/demo", title: "Demo highlights", position: 0, healthStatus: .unknown,
      lastHealthCheck: nil, createdAt: nil, updatedAt: nil
    )]
    let (screen, viewModel) = videoLinks(service)
    let gate = makeGate()
    await assertRefreshKeepsRows(screen, label: "Loading video links", row: "Demo highlights", gate: gate,
                                 isLoading: { viewModel.isLoading }, arm: { service.fetchGate = gate },
                                 refresh: { await viewModel.load() })
  }

  // MARK: - Communication templates

  private func templates(
    _ service: MockCommunicationTemplatesService
  ) -> (CommunicationTemplatesView, CommunicationTemplatesViewModel) {
    let viewModel = CommunicationTemplatesViewModel(service: service)
    return (CommunicationTemplatesView(viewModel: viewModel), viewModel)
  }

  func test_templates_coldLoad_showsSkeleton() async {
    let service = MockCommunicationTemplatesService()
    let gate = makeGate()
    service.fetchGate = gate
    await assertColdLoadShowsSkeleton(templates(service).0, label: "Loading templates", gate: gate)
  }

  func test_templates_refresh_keepsRows() async {
    let service = MockCommunicationTemplatesService()
    service.mockTemplates = [CommunicationTemplate(
      id: "t1", userId: Self.athleteId, name: "Demo intro email", type: .email, body: "Hello",
      variables: [], createdAt: Self.now, updatedAt: Self.now
    )]
    let (screen, viewModel) = templates(service)
    let gate = makeGate()
    await assertRefreshKeepsRows(screen, label: "Loading templates", row: "Demo intro email", gate: gate,
                                 isLoading: { viewModel.isLoading }, arm: { service.fetchGate = gate },
                                 refresh: { await viewModel.loadTemplates() })
  }

  // MARK: - Empty or failed load: the skeleton goes away (never an endless skeleton)

  func test_coaches_emptyOrFailedLoad_settlesWithoutSkeleton() async {
    for failed in [false, true] {
      let service = MockCoachesService()
      service.shouldThrowFetchCoaches = failed
      let gate = makeGate()
      let (screen, viewModel) = coaches(service, MissingCache(gate: gate))
      await assertSettlesWithoutSkeleton(screen, label: "Loading coaches", failed: failed, gate: gate,
                                         isLoading: { viewModel.isLoading })
    }
  }

  func test_schools_emptyOrFailedLoad_settlesWithoutSkeleton() async {
    for failed in [false, true] {
      let service = MockSchoolsService()
      service.shouldThrowError = failed
      let gate = makeGate()
      let (screen, viewModel) = schools(service, MissingCache(gate: gate))
      await assertSettlesWithoutSkeleton(screen, label: "Loading schools", failed: failed, gate: gate,
                                         isLoading: { viewModel.isLoading })
    }
  }

  func test_interactions_emptyOrFailedLoad_settlesWithoutSkeleton() async {
    for failed in [false, true] {
      let service = MockInteractionsService()
      let gate = makeGate()
      let (screen, viewModel) = interactions(service, MissingCache(gate: gate))
      // The flag fails every fetch, so set it once the schools fetch is behind the held load.
      await assertSettlesWithoutSkeleton(screen, label: "Loading interactions", failed: failed, gate: gate,
                                         isLoading: { viewModel.isLoading },
                                         onEntered: { service.shouldSucceed = !failed })
    }
  }

  func test_events_emptyOrFailedLoad_settlesWithoutSkeleton() async {
    for failed in [false, true] {
      let service = MockEventsService()
      service.shouldThrowFetchEvents = failed
      let gate = makeGate()
      let (screen, viewModel) = events(service, MissingCache(gate: gate))
      await assertSettlesWithoutSkeleton(screen, label: "Loading events", failed: failed, gate: gate,
                                         isLoading: { viewModel.isLoading })
    }
  }

  func test_deadlines_emptyOrFailedLoad_settlesWithoutSkeleton() async {
    for failed in [false, true] {
      let service = MockDeadlinesService()
      service.fetchError = failed ? URLError(.notConnectedToInternet) : nil
      let gate = makeGate()
      service.fetchGate = gate
      let (screen, viewModel) = deadlines(service)
      await assertSettlesWithoutSkeleton(screen, label: "Loading deadlines", failed: failed, gate: gate,
                                         isLoading: { viewModel.isLoading })
    }
  }

  func test_tasks_emptyOrFailedLoad_settlesWithoutSkeleton() async {
    for failed in [false, true] {
      let service = MockTasksService()
      service.shouldThrowFetchError = failed
      let gate = makeGate()
      let (screen, viewModel) = tasks(service, MissingCache(gate: gate))
      await assertSettlesWithoutSkeleton(screen, label: "Loading tasks", failed: failed, gate: gate,
                                         isLoading: { viewModel.isLoading })
    }
  }

  func test_offers_emptyOrFailedLoad_settlesWithoutSkeleton() async {
    for failed in [false, true] {
      let service = MockOffersService()
      service.shouldThrowFetchError = failed
      let gate = makeGate()
      let (screen, viewModel) = offers(service, MissingCache(gate: gate))
      await assertSettlesWithoutSkeleton(screen, label: "Loading offers", failed: failed, gate: gate,
                                         isLoading: { viewModel.isLoading })
    }
  }

  func test_documents_emptyOrFailedLoad_settlesWithoutSkeleton() async {
    for failed in [false, true] {
      let service = MockDocumentsService()
      service.shouldThrowFetchDocuments = failed
      let gate = makeGate()
      let (screen, viewModel) = documents(service, MissingCache(gate: gate))
      await assertSettlesWithoutSkeleton(screen, label: "Loading documents", failed: failed, gate: gate,
                                         isLoading: { viewModel.isLoading })
    }
  }

  func test_notifications_emptyOrFailedLoad_settlesWithoutSkeleton() async {
    for failed in [false, true] {
      let service = MockNotificationsService()
      service.fetchError = failed ? URLError(.notConnectedToInternet) : nil
      let gate = makeGate()
      service.fetchGate = gate
      let (screen, viewModel) = notifications(service)
      await assertSettlesWithoutSkeleton(screen, label: "Loading notifications", failed: failed, gate: gate,
                                         isLoading: { viewModel.isLoading })
    }
  }

  func test_drafts_emptyOrFailedLoad_settlesWithoutSkeleton() async {
    for failed in [false, true] {
      let api = MockInboundDraftsAPIService()
      api.errorToThrow = failed ? URLError(.notConnectedToInternet) : nil
      let gate = makeGate()
      api.fetchGate = gate
      let (screen, viewModel) = drafts(api)
      await assertSettlesWithoutSkeleton(screen, label: "Loading drafts", failed: failed, gate: gate,
                                         isLoading: { viewModel.isLoading })
    }
  }

  func test_suggestions_emptyOrFailedLoad_settlesWithoutSkeleton() async {
    for failed in [false, true] {
      let service = MockDashboardService()
      service.shouldThrowFetchSuggestions = failed
      let gate = makeGate()
      service.fetchGate = gate
      let (screen, viewModel) = suggestions(service)
      await assertSettlesWithoutSkeleton(screen, label: "Loading action items", failed: failed, gate: gate,
                                         isLoading: { viewModel.isSuggestionsLoading },
                                         start: { await viewModel.fetchSuggestions() })
    }
  }

  func test_activity_emptyOrFailedLoad_settlesWithoutSkeleton() async {
    for failed in [false, true] {
      let service = MockActivityFeedService()
      service.shouldThrowOnInteractions = failed
      let gate = makeGate()
      let (screen, viewModel) = activity(service, MissingCache(gate: gate))
      await assertSettlesWithoutSkeleton(screen, label: "Loading activity", failed: failed, gate: gate,
                                         isLoading: { viewModel.isLoading })
    }
  }

  func test_videoLinks_emptyOrFailedLoad_settlesWithoutSkeleton() async {
    for failed in [false, true] {
      let service = MockVideoLinksService()
      service.fetchError = failed ? URLError(.notConnectedToInternet) : nil
      let gate = makeGate()
      service.fetchGate = gate
      let (screen, viewModel) = videoLinks(service)
      await assertSettlesWithoutSkeleton(screen, label: "Loading video links", failed: failed, gate: gate,
                                         isLoading: { viewModel.isLoading })
    }
  }

  func test_templates_emptyOrFailedLoad_settlesWithoutSkeleton() async {
    for failed in [false, true] {
      let service = MockCommunicationTemplatesService()
      service.shouldThrowOnFetch = failed
      let gate = makeGate()
      service.fetchGate = gate
      let (screen, viewModel) = templates(service)
      await assertSettlesWithoutSkeleton(screen, label: "Loading templates", failed: failed, gate: gate,
                                         isLoading: { viewModel.isLoading })
    }
  }
}
