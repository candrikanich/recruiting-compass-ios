import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// The 14 list screens of #707, rendered for real (view model injected, services mocked) and read through
/// `VoiceOverProbe`.
///
/// Cold load: the first fetch is held, so each screen must show its skeleton: one "Loading <thing>" element.
/// Refresh: with rows on screen and a reload held, the rows stay and the skeleton does not appear.
/// (Empty and failed loads: `SkeletonScreensSettleTests`.)
/// These check behaviour, not source text, so a dead branch, a flag, `.hidden()`, an `EmptyView` or a wrong
/// loading condition fails here however it is spelled.
final class SkeletonScreensTests: SkeletonScreenTestCase {
  // MARK: - Coaches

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
}
