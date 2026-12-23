import SwiftUI

/// Tops an event form that opened with details from somewhere else.
struct PrefilledEventNote: View {
  /// Nil when the event is the user's own.
  let athleteName: String?

  var body: some View {
    Section {
      if let athleteName {
        LabeledContent("Athlete", value: athleteName)
      }
      Text("We filled in what we could find. Check the details before you create this event.")
        .font(.brand(.footnote))
        .foregroundStyle(.secondary)
    }
  }
}

/// The dates found on a page when it isn't clear which one is the event's.
struct EventDateChoicesSection: View {
  let viewModel: CreateEventViewModel

  var body: some View {
    Section {
      ForEach(viewModel.dateChoices) { choice in
        row(choice, isChosen: viewModel.isChosen(choice))
      }
    } header: {
      Text("Dates on this page")
    } footer: {
      Text("Pick the right one, or choose another date below.")
    }
  }

  private func row(_ choice: EventDateChoice, isChosen: Bool) -> some View {
    Button { viewModel.choose(choice) } label: {
      HStack {
        VStack(alignment: .leading, spacing: 2) {
          Text(choice.dateText)
            .foregroundStyle(.primary)
          if !choice.context.isEmpty {
            Text(choice.context)
              .font(.brand(.caption))
              .foregroundStyle(.secondary)
          }
        }
        Spacer()
        if isChosen {
          Image(systemName: "checkmark")
            .foregroundStyle(.tint)
            .accessibilityHidden(true)
        }
      }
      .frame(minHeight: 44)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(isChosen ? .isSelected : [])
  }
}

/// A date picker always shows a date, which would pass today off as the event's. `MultiDatePicker` is the system
/// calendar that can start with nothing selected.
struct EmptyStartDateRow: View {
  let onChoose: (Date) -> Void
  @State private var isShowingCalendar = false

  var body: some View {
    Button { isShowingCalendar.toggle() } label: {
      LabeledContent("Start date *") {
        Text("Choose a date")
          .foregroundStyle(.tint)
      }
      .frame(minHeight: 44)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(String(localized: "Start date, required field"))
    .accessibilityValue(String(localized: "Not chosen"))
    .accessibilityHint(isShowingCalendar ? String(localized: "Hides the calendar") : String(localized: "Shows a calendar"))
    .accessibilityIdentifier("choose-start-date-button")

    if isShowingCalendar {
      MultiDatePicker("Start date", selection: Binding(
        get: { [] },
        set: { days in
          guard let day = days.first.flatMap({ Calendar.current.date(from: $0) }) else { return }
          onChoose(day)
        }
      ))
      .tint(.accentColor)
      .accessibilityIdentifier("start-date-calendar")
    }
  }
}

private extension EventDateChoice {
  var dateText: String {
    let day = Date.FormatStyle.dateTime.weekday(.abbreviated).month(.abbreviated).day().year()
    guard let end else { return start.formatted(day) }
    return String(localized: "\(start.formatted(day)) to \(end.formatted(day))")
  }
}
