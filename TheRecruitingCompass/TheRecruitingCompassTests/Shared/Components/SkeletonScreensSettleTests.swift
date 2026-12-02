import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// The other half of the Must-never "never show a skeleton forever": on each of the 14 screens, once an empty or
/// failed load ends, the skeleton is gone so the screen's empty or error state can show.
final class SkeletonScreensSettleTests: SkeletonScreenTestCase {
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
      // Without a player profile there are no NCAA milestones either, so the list is truly empty.
      let noProfile = MockPreferenceService()
      noProfile.errorToThrow = URLError(.notConnectedToInternet)
      let (screen, viewModel) = deadlines(service, preferences: noProfile)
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
