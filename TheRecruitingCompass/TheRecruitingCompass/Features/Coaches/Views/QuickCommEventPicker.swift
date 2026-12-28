import SwiftUI

/// "Which event is this about?" on the compose screen, for templates about one event.
/// Lists the athlete's own events, upcoming first. Mirrors web `EventPicker.vue`.
struct QuickCommEventPicker: View {
  let viewModel: QuickCommunicationViewModel

  private var hasEvents: Bool {
    !viewModel.upcomingEvents.isEmpty || !viewModel.pastEvents.isEmpty
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text("Which event is this about?")
        .font(.brand(.subheadline, weight: .medium))
        .accessibilityHidden(!viewModel.eventsFailed && hasEvents)
      if viewModel.eventsFailed {
        hint("Couldn't load your events. Try again, or continue and type the details.")
        Button("Try again") { Task { await viewModel.loadResolverInputs() } }
          .frame(minHeight: 44)
          .accessibilityIdentifier("quickCommEventRetry")
      } else if hasEvents {
        picker
        if viewModel.isReworded && viewModel.selectedEventId != nil {
          hint("You changed this message, so check that its event details are right.")
        }
      } else {
        hint("You haven't saved any events yet. Continue to type the details.")
      }
    }
  }

  @ViewBuilder
  private var picker: some View {
    Picker("Which event is this about?", selection: Binding(
      get: { viewModel.selectedEventId }, set: { viewModel.selectEvent($0) })) {
      Text("Choose an event").tag(String?.none)
      section("Upcoming", events: viewModel.upcomingEvents)
      section("Past", events: viewModel.pastEvents)
    }
    .pickerStyle(.menu)
    .frame(minHeight: 44)
    .accessibilityIdentifier("quickCommEventPicker")
  }

  @ViewBuilder
  private func section(_ title: LocalizedStringKey, events: [EventLite]) -> some View {
    if !events.isEmpty {
      Section(title) {
        ForEach(events, id: \.id) { event in
          Text([event.name, TemplateComputed.eventDates(event)].compactMap { $0 }.joined(separator: " · "))
            .tag(event.id)
        }
      }
    }
  }

  private func hint(_ text: LocalizedStringKey) -> some View {
    Text(text)
      .font(.brand(.caption))
      .foregroundStyle(.secondary)
  }
}
