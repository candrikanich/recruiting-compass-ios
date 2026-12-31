import Foundation

/// The events linked to one school, either way. Mirrors web `useSchoolEvents.ts`.
@Observable
@MainActor
final class SchoolEventsViewModel {
  nonisolated deinit {}

  struct Item: Identifiable {
    let event: FullEvent
    /// Being there says nothing about interest in this athlete, so the words don't either.
    let attendanceNote: String?
    var id: String { event.id }
  }

  /// Nil until the first load finishes.
  private(set) var items: [Item]?
  private(set) var loadFailed = false

  private let schoolId: String
  private let service: any SchoolEventsManaging
  private let today: () -> String

  init(
    schoolId: String, service: any SchoolEventsManaging = SchoolEventsServiceImpl(),
    today: @escaping () -> String = { DateFormatting.dateOnlyString(from: Date()) }
  ) {
    self.schoolId = schoolId
    self.service = service
    self.today = today
  }

  func load() async {
    loadFailed = false
    do {
      async let own = service.fetchOwnEvents(schoolId: schoolId)
      async let listed = service.fetchListedEvents(schoolId: schoolId)
      var byId: [String: Item] = [:]
      for event in try await own { byId[event.id] = Item(event: event, attendanceNote: nil) }
      for row in try await listed {
        guard let event = row.event else { continue }
        byId[event.id] = Item(event: event, attendanceNote: Self.note(row.attendance))
      }
      items = inViewingOrder(Array(byId.values))
    } catch is CancellationError {
      return
    } catch {
      loadFailed = true
    }
  }

  /// What's coming up first, soonest at the top, then what's over, newest first.
  private func inViewingOrder(_ items: [Item]) -> [Item] {
    let today = today()
    let upcoming = items.filter { !$0.event.isOver(today: today) }
    let past = items.filter { $0.event.isOver(today: today) }
    return upcoming.sorted { $0.event.startDate < $1.event.startDate }
      + past.sorted { $0.event.startDate > $1.event.startDate }
  }

  private static func note(_ attendance: String) -> String? {
    switch attendance {
    case "confirmed": return String(localized: "You marked this school's coaches as confirmed.")
    case "expected": return String(localized: "This school's coaches are advertised, not confirmed.")
    default: return nil
    }
  }
}
