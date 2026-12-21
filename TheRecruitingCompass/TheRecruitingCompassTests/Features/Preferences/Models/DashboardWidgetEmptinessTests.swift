import XCTest
@testable import TheRecruitingCompass

/// The pure empty rules for the Home widgets (ios#426, mirrors web#1384).
final class DashboardWidgetEmptinessTests: XCTestCase {
  nonisolated deinit {}

  private func emptiness(
    _ id: DashboardWidgetID, load: DashboardWidgetLoad?, count: Int = 0
  ) -> DashboardWidgetEmptiness {
    DashboardWidgetEmptiness(loads: load.map { [id: $0] } ?? [:], counts: [id: count])
  }

  func test_hideableWidget_isEmpty_onlyWhenLoadedWithNothing() {
    for id in DashboardWidgetID.hideableWhenEmpty {
      XCTAssertTrue(emptiness(id, load: .loaded).isEmpty(id), "\(id) loaded with 0 items is empty")
      XCTAssertFalse(emptiness(id, load: .loaded, count: 2).isEmpty(id), "\(id) with data is not empty")
      XCTAssertFalse(emptiness(id, load: .loading).isEmpty(id), "\(id) still loading keeps its placeholder")
      XCTAssertFalse(emptiness(id, load: nil).isEmpty(id), "\(id) never loaded is treated as loading")
      XCTAssertFalse(emptiness(id, load: .failed).isEmpty(id), "\(id) failed must not be hidden as empty")
    }
  }

  func test_entryPointWidgets_neverHide() {
    for id in [DashboardWidgetID.quickTasks, .recruitingCalendar] {
      XCTAssertFalse(id.hidesWhenEmpty)
      XCTAssertFalse(emptiness(id, load: .loaded).isEmpty(id), "\(id) stays even with nothing in it")
    }
  }

  func test_hideableSet_isTheSevenDataWidgets() {
    XCTAssertEqual(
      Set(DashboardWidgetID.hideableWhenEmpty),
      [.actionItems, .coachFollowup, .upcomingEvents, .atAGlance, .performance, .interactionTrends, .recentActivity]
    )
  }

  func test_hiddenForEmpty_excludesWidgetsTheUserTurnedOff() {
    var visibility = WidgetVisibility.default
    visibility.eventsSummary = false
    let all = DashboardWidgetEmptiness(
      loads: Dictionary(uniqueKeysWithValues: DashboardWidgetID.hideableWhenEmpty.map { ($0, .loaded) }),
      counts: [:]
    )

    let hidden = all.hiddenForEmpty(visibility: visibility)

    XCTAssertFalse(hidden.contains(.upcomingEvents), "hidden by choice, not for being empty")
    XCTAssertTrue(hidden.contains(.performance))
    XCTAssertEqual(hidden.count, DashboardWidgetID.hideableWhenEmpty.count - 1)
  }

  func test_hiddenForEmpty_isEmptyWhenEverythingHasDataLoadsOrFailed() {
    let visibility = WidgetVisibility.default
    let ids = DashboardWidgetID.hideableWhenEmpty
    let withData = DashboardWidgetEmptiness(
      loads: Dictionary(uniqueKeysWithValues: ids.map { ($0, .loaded) }),
      counts: Dictionary(uniqueKeysWithValues: ids.map { ($0, 1) })
    )
    let failed = DashboardWidgetEmptiness(loads: Dictionary(uniqueKeysWithValues: ids.map { ($0, .failed) }), counts: [:])

    XCTAssertTrue(withData.hiddenForEmpty(visibility: visibility).isEmpty)
    XCTAssertTrue(failed.hiddenForEmpty(visibility: visibility).isEmpty)
    XCTAssertTrue(DashboardWidgetEmptiness().hiddenForEmpty(visibility: visibility).isEmpty)
  }
}
