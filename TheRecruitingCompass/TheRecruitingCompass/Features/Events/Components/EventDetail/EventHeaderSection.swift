import SwiftUI

struct EventHeaderSection: View {
  let event: FullEvent
  let formattedDateRange: String
  let formattedCost: String?
  let costAccessibilityLabel: String?

  var body: some View {
    Section {
      HStack {
        EventTypeBadge(type: event.type)
        Spacer()
        EventStatusBadge(status: event.status())
      }
      .accessibilityElement(children: .combine)
      .accessibilityLabel(String(localized: "\(event.name), \(EventType(rawValue: event.type)?.displayName ?? event.type), \(formattedDateRange), \(event.status().label)"))

      Label(formattedDateRange, systemImage: "calendar")
        .accessibilityLabel(String(localized: "Date: \(formattedDateRange)"))
      if let timeText = timeRangeText {
        Label(timeText, systemImage: "clock")
          .accessibilityLabel(String(localized: "Time: \(timeText)"))
      }
      if let checkinTime = TimeOfDay.display(event.checkinTime) {
        Label("Check-in: \(checkinTime)", systemImage: "checkmark.circle")
          .accessibilityLabel(String(localized: "Check-in time: \(checkinTime)"))
      }
      if let costText = formattedCost {
        Label(costText, systemImage: "dollarsign.circle")
          .accessibilityLabel(costAccessibilityLabel ?? "")
      }
      if let source = event.eventSource, !source.isEmpty {
        Label(EventSource(rawValue: source)?.displayName ?? source, systemImage: "pin")
          .foregroundStyle(.secondary)
          .accessibilityLabel(String(localized: "Source: \(EventSource(rawValue: source)?.displayName ?? source)"))
      }
    } header: {
      Text("Event info")
    }
  }

  private var timeRangeText: String? {
    guard let start = TimeOfDay.display(event.startTime) else { return nil }
    guard let end = TimeOfDay.display(event.endTime) else { return start }
    return "\(start) – \(end)"
  }
}
