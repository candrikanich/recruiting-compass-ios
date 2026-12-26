import Foundation
import Observation

/// Calendar: the family's events and all deadlines in one dated list. Loading, saving and deleting stay with each
/// list's own view model, so one failing never hides the other.
@Observable
@MainActor
final class CalendarViewModel {

  nonisolated deinit {}

  let events: EventsListViewModel
  let deadlines: DeadlinesListViewModel

  var filter: CalendarFilter = .all
  var searchText = ""
  var showsMonth = false
  var showsPast = false
  var displayedMonth = Date.now
  /// "YYYY-MM-DD".
  var selectedDay: String?
  private(set) var hasTriedLoading = false

  private let now: () -> Date

  init(events: EventsListViewModel? = nil, deadlines: DeadlinesListViewModel? = nil, now: @escaping () -> Date = { .now }) {
    self.events = events ?? EventsListViewModel()
    self.deadlines = deadlines ?? DeadlinesListViewModel()
    // One screen, one plan: the calendar view connects the events gate to the store.
    self.deadlines.writeGate = self.events.writeGate
    self.now = now
  }

  var isLoading: Bool { events.isLoading || deadlines.isLoading }
  var showsSkeleton: Bool { allItems.isEmpty && (isLoading || !hasTriedLoading) }
  var hasFailure: Bool { events.loadFailed || deadlines.loadFailed }

  private var allItems: [CalendarItem] {
    [CalendarItem](events: events.events, deadlines: deadlines.unifiedDeadlines)
  }

  var visibleItems: [CalendarItem] { allItems.filtered(by: filter, search: searchText) }
  var upcoming: [CalendarMonthGroup] { visibleItems.upcoming(from: today).groupedByMonth }
  var past: [CalendarItem] { visibleItems.past(before: today) }
  var selectedDayItems: [CalendarItem] { selectedDay.map { visibleItems.on(day: $0) } ?? [] }

  private var today: String { Self.dayFormatter.string(from: now()) }

  // MARK: - Loading

  func load() async {
    async let eventsLoaded: Void = events.loadEvents()
    async let deadlinesLoaded: Void = deadlines.loadDeadlines()
    async let schoolsLoaded: Void = deadlines.loadSchools()
    _ = await (eventsLoaded, deadlinesLoaded, schoolsLoaded)
    hasTriedLoading = true
  }

  // MARK: - Changes

  /// False, with the subscription notice showing, on a read-only plan. A refused delete removes no rows and returns
  /// no error, so without this the row would vanish and come back.
  func canChange() -> Bool { !events.writeGate.blocksWrite() }

  /// A failed delete. A failed load has its own row in the list, and a failed save is shown in its form.
  var actionError: String? { events.errorMessage ?? deadlines.errorMessage }

  var isShowingActionError: Bool {
    get { actionError != nil }
    set {
      guard !newValue else { return }
      events.errorMessage = nil
      deadlines.errorMessage = nil
    }
  }

  func delete(_ item: CalendarItem) async {
    guard canChange() else { return }
    switch item {
    case .event(let event): await events.deleteEvent(id: event.id)
    case .deadline(let deadline):
      if let own = deadline.userDeadline { await deadlines.removeDeadline(own) }
    }
  }

  // MARK: - Month view

  var monthDays: [CalendarDay] {
    let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: displayedMonth)
    guard let year = parts.year, let month = parts.month else { return [] }
    return DeadlinesMerge.buildCalendarGrid(year: year, month: month)
  }

  var displayedMonthTitle: String { Self.monthFormatter.string(from: displayedMonth) }

  func showMonth(offsetBy months: Int) {
    guard let month = Calendar.current.date(byAdding: .month, value: months, to: displayedMonth) else { return }
    displayedMonth = month
    selectedDay = nil
  }

  // MARK: - Formatting

  static func monthTitle(_ month: String) -> String {
    dayFormatter.date(from: "\(month)-01").map(monthFormatter.string(from:)) ?? month
  }

  static func dayTitle(_ day: String) -> String {
    dayFormatter.date(from: day)?.formatted(date: .complete, time: .omitted) ?? day
  }

  private static let dayFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateFormat = "yyyy-MM-dd"
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.timeZone = .current
    formatter.locale = Locale(identifier: "en_US_POSIX")
    return formatter
  }()

  private static let monthFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.setLocalizedDateFormatFromTemplate("MMMM yyyy")
    return formatter
  }()
}
