import SwiftUI

/// What Calendar shows. Mirrors web `utils/calendarItems.ts` (web#2367).
enum CalendarFilter: String, CaseIterable, Identifiable, Hashable, Sendable {
  case all, events, deadlines

  var id: String { rawValue }

  var title: String {
    switch self {
    case .all: String(localized: "All")
    case .events: String(localized: "Events")
    case .deadlines: String(localized: "Deadlines")
    }
  }
}

/// A camp or showcase step still to do.
struct CalendarStep {
  let event: FullEvent
  let step: EventStep
}

enum CalendarItem: Identifiable {
  case event(FullEvent)
  case deadline(UnifiedDeadline)
  case step(CalendarStep)

  var id: String {
    switch self {
    case .event(let event): "event-\(event.id)"
    case .deadline(let deadline): "deadline-\(deadline.id)"
    case .step(let item): "step-\(item.event.id)-\(item.step.key)"
    }
  }

  var title: String {
    switch self {
    case .event(let event): event.name
    case .deadline(let deadline): deadline.label
    case .step(let item): item.step.title
    }
  }

  /// First day, "YYYY-MM-DD".
  var date: String {
    switch self {
    case .event(let event): String(event.startDate.prefix(10))
    case .deadline(let deadline): deadline.date
    case .step(let item): item.step.dueOn
    }
  }

  /// Last day. An end before the start is ignored.
  var lastDay: String {
    guard case .event(let event) = self, let end = event.endDate.map({ String($0.prefix(10)) }), end > date else { return date }
    return end
  }

  var color: Color {
    switch self {
    case .event: Color.accentPrimary
    case .deadline(let deadline): deadline.color
    case .step: Color.Category.slate
    }
  }

  fileprivate func matches(_ search: String) -> Bool {
    switch self {
    case .event(let event):
      [event.name, event.description, event.location, event.address, event.city]
        .contains { $0?.localizedStandardContains(search) ?? false }
    case .deadline(let deadline):
      deadline.label.localizedStandardContains(search)
    case .step(let item):
      [item.step.title, item.event.name].contains { $0.localizedStandardContains(search) }
    }
  }
}

struct CalendarMonthGroup: Identifiable {
  /// "YYYY-MM".
  let month: String
  let items: [CalendarItem]
  var id: String { month }
}

extension [CalendarItem] {
  /// Events, their open steps and deadlines in one list, soonest first.
  init(events: [FullEvent], deadlines: [UnifiedDeadline], steps: [CalendarStep] = []) {
    self = (events.map(CalendarItem.event) + deadlines.map(CalendarItem.deadline) + steps.map(CalendarItem.step))
      .sorted { ($0.date, $0.title) < ($1.date, $1.title) }
  }

  func filtered(by filter: CalendarFilter, search: String) -> [CalendarItem] {
    let needle = search.trimmingCharacters(in: .whitespacesAndNewlines)
    return self.filter { item in
      let isKind = switch (filter, item) {
      // A step is something due, so it sits with the deadlines.
      case (.all, _), (.events, .event), (.deadlines, .deadline), (.deadlines, .step): true
      default: false
      }
      return isKind && (needle.isEmpty || item.matches(needle))
    }
  }

  /// A camp's second day is still upcoming.
  func upcoming(from today: String) -> [CalendarItem] {
    filter { $0.lastDay >= today }
  }

  /// Newest first.
  func past(before today: String) -> [CalendarItem] {
    filter { $0.lastDay < today }.reversed()
  }

  func on(day: String) -> [CalendarItem] {
    filter { $0.date <= day && $0.lastDay >= day }
  }

  /// Consecutive items of the same month, in list order.
  var groupedByMonth: [CalendarMonthGroup] {
    reduce(into: []) { groups, item in
      let month = String(item.date.prefix(7))
      if let last = groups.last, last.month == month {
        groups[groups.count - 1] = CalendarMonthGroup(month: month, items: last.items + [item])
      } else {
        groups.append(CalendarMonthGroup(month: month, items: [item]))
      }
    }
  }
}
