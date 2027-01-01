#if DEBUG
import SwiftUI

/// Debug-only launch target (`--event-dates-gallery`, optional `--event-dates-over`): the real event picker and
/// check before sending, over a made-up athlete's events dated from today. Compiled out of Release.
struct EventDatesGalleryApp: App {
  var body: some Scene {
    WindowGroup { EventDatesGalleryView() }
  }
}

private struct EventDatesGalleryView: View {
  /// Far enough ahead that its month and day alone would read as last year's.
  static let farAhead = 200
  static let over = -30

  @State private var viewModel = QuickCommunicationViewModel(
    coach: Coach(id: "c1", firstName: "Jordan", lastName: "Delgado", email: "coach@example.com", phone: nil,
                 position: "Head coach", schoolId: "s1", createdAt: "", updatedAt: ""),
    schoolName: "Lakeshore University",
    templatesService: GalleryTemplates(),
    templateVariablesService: GalleryRegistry(),
    contextService: GalleryContext(),
    contactWindowService: GalleryContactWindows())

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        QuickCommEventPicker(viewModel: viewModel)
        Text(viewModel.cleanBody)
          .accessibilityIdentifier("eventDatesMessage")
        PreSendCheckSection(issues: viewModel.preSendIssues)
      }
      .padding()
    }
    .task {
      // The school's saved answers would wait on a backend there isn't, after the events are in.
      Task { await viewModel.loadResolverInputs() }
      while viewModel.resolvedContext == nil && !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(50))
      }
      viewModel.selectTemplate(CommunicationTemplate(
        id: "t1", userId: "", name: "Showcase", type: .email,
        body: "Coach Delgado,\n\nI'll be at {{eventName}} on {{eventDates}}.",
        variables: nil, createdAt: "", updatedAt: "", requiredVariables: ["eventName"]))
      viewModel.selectEvent(ProcessInfo.processInfo.arguments.contains("--event-dates-over") ? "over" : "ahead")
    }
  }
}

private struct GalleryTemplates: CommunicationTemplatesServicing {
  func fetchTemplates() async throws -> [CommunicationTemplate] { [] }
  func fetchAssembledMessages() async throws -> [String: AssembledMessage] { [:] }
  func createTemplate(formData: TemplateFormData) async throws -> CommunicationTemplate {
    throw URLError(.unsupportedURL)
  }
  func updateTemplate(id: String, formData: TemplateFormData) async throws -> CommunicationTemplate {
    throw URLError(.unsupportedURL)
  }
  func deleteTemplate(id: String) async throws {}
}

private struct GalleryRegistry: TemplateVariablesServicing {
  func fetchRegistry() async throws -> [TemplateVariableDef] {
    [TemplateVariableDef(key: "eventName", label: "Event name", category: "event",
                         sourceType: .column, sourcePath: "column:events.name"),
     TemplateVariableDef(key: "eventDates", label: "Event dates", category: "event", sourceType: .computed)]
  }
}

private struct GalleryContactWindows: ContactWindowServicing {
  func fetchRules() async throws -> [ContactWindowRule] { [] }
}

private struct GalleryContext: TemplateContextProviding {
  func buildContext(coach: Coach, school: School?, athleteUserId: String?,
                    authored: [String: String], now: Date) async -> ResolverContext {
    let events = [("ahead", EventDatesGalleryView.farAhead), ("over", EventDatesGalleryView.over)].map { id, days in
      let day = Calendar.current.date(byAdding: .day, value: days, to: now) ?? now
      return EventLite(name: "Prospect Camp", startDate: LocalDateString.today(now: day), endDate: nil,
                       location: nil, city: nil, state: nil, url: nil, id: id)
    }
    return ResolverContext(tables: [:], prefs: [:], authored: authored, derived: [:], metrics: [],
                           events: events, now: now)
  }
}
#endif
