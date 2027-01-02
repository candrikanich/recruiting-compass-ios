#if DEBUG
import SwiftUI

/// Debug-only launch target (`--period-note-gallery <scenario>`): the real message sheet, event forms and explainer
/// over a made-up athlete and school on a fixed day, so UI tests see each note without signing in. Launch it with
/// `--uitesting` and an unreachable backend: nothing here needs one. Compiled out of Release.
struct PeriodNoteGalleryApp: App {
  var body: some Scene {
    WindowGroup { PeriodNoteGalleryView() }
  }
}

private struct PeriodNoteGalleryView: View {
  private let scenario: String
  @State private var editData: EditEventData

  init() {
    scenario = LaunchEnvironment.periodNoteGalleryScenario(arguments: ProcessInfo.processInfo.arguments) ?? ""
    var data = EditEventData()
    data.name = "Example campus visit"
    data.type = .unofficialVisit
    data.startDate = "2027-01-08"
    data.schoolId = "s1"
    _editData = State(initialValue: data)
  }

  var body: some View {
    screen
      .environment(\.periodNoteService, service)
      .environment(AuthManager.shared)
      .environment(FamilyManager.shared)
      .environment(NuxProgressManager.shared)
  }

  /// A recruiting shutdown for messages and a dead period for visits, unless the scenario says otherwise.
  private var service: PeriodNoteService {
    let fails = scenario.hasSuffix("failure")
    let day: String = switch scenario {
    case "message": "2026-12-25"
    case "message-dead": "2027-01-08"
    case "message-quiet": "2026-12-29"
    default: scenario.hasPrefix("message") ? "2026-12-25" : "2026-12-29"
    }
    let now = DateFormatting.parseDateOnly(day) ?? .now
    return PeriodNoteService(
      athleteDetails: { _ in
        if fails { throw URLError(.notConnectedToInternet) }
        var details = PlayerDetails.default
        details.primarySport = "Baseball"
        details.gender = "male"
        details.graduationYear = 2029
        return details
      },
      schoolDivision: { _ in "D1" },
      now: { now },
      athleteSource: .athlete(userId: "athlete")
    )
  }

  @ViewBuilder
  private var screen: some View {
    switch scenario {
    case "create-event", "create-event-failure":
      NavigationStack { createEvent }
    case "edit-event":
      EditEventSheet(
        editData: $editData, schoolNames: ["s1": "Example State University"], savedSchoolId: "s1",
        isSaving: false, onSave: {}, onCancel: {})
    case "explainer":
      NavigationStack { HelpSectionDetailView(section: .recruitingPeriods) }
    case "explainer-wide":
      NavigationStack { HelpSectionDetailView(section: .recruitingPeriods) }
        .environment(\.horizontalSizeClass, .regular)
    case "coach-card":
      MessageEntryPoint { open in
        CoachCardView(coach: coach, schoolName: "Example State University", onQuickCommunication: open)
          .padding()
      }
    case "coach-detail":
      NavigationStack { CoachDetailView(coachId: coach.id, allCoaches: [coach]) }
    case "coach-followup":
      ScrollView { CoachFollowupWidget(coaches: [coach], allCoaches: [coach], schools: []) }
    default:
      QuickCommunicationView(context: QuickCommunicationContext(coach: coach, schoolName: "Example State University"))
    }
  }

  /// Presents the sheet for a card, the way the coach lists do.
  private struct MessageEntryPoint<Card: View>: View {
    @ViewBuilder let card: (@escaping (QuickCommunicationContext) -> Void) -> Card
    @State private var context: QuickCommunicationContext?

    var body: some View {
      card { context = $0 }
        .sheet(item: $context) { QuickCommunicationView(context: $0) }
    }
  }

  @ViewBuilder
  private var createEvent: some View {
    // No family, so nothing reaches a backend and a save is refused on the device.
    CreateEventView(
      viewModel: CreateEventViewModel(
        eventsService: EventsServiceImpl(supabaseManager: .shared), userId: "u1", familyUnitId: "",
        draft: EventDraft(data: Self.visit)),
      onEventCreated: { _ in })
  }

  private static var visit: CreateEventData {
    var data = CreateEventData()
    data.type = .unofficialVisit
    data.name = "Example campus visit"
    data.startDate = DateFormatting.parseDateOnly("2027-01-08")
    data.schoolId = "s1"
    return data
  }

  private var coach: Coach {
    Coach(
      id: "c1", firstName: "Jordan", lastName: "Example", email: "coach@example.edu", phone: "555-0100",
      position: nil, schoolId: "s1", twitterHandle: nil, instagramHandle: nil, notes: nil, tags: [], source: nil,
      responsivenessScore: 0, lastContactDate: nil, nextContactDate: nil, followUpThresholdDays: nil,
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z")
  }
}
#endif
