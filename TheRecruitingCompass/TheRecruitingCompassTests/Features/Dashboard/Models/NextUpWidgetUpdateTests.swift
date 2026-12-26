import XCTest
@testable import TheRecruitingCompass

final class NextUpWidgetUpdateTests: XCTestCase {
  nonisolated deinit {}

  private func update(
    _ input: NextUpContent.Input, isShown: Bool = true, isSavedCopy: Bool = false, isAccessRefused: Bool = false,
    queuedCount: Int = 0, isParent: Bool = false, athlete: String? = nil
  ) -> NextUpWidgetUpdate {
    NextUpWidgetUpdate(
      content: NextUpContent(input), isShown: isShown, isSavedCopy: isSavedCopy,
      isAccessRefused: isAccessRefused, queuedCount: queuedCount, isParent: isParent, athleteFullName: athlete,
      schoolName: { ["school-1": "Ridgeline State"][$0] })
  }

  private var doneSetup: NextUpContent.Input {
    var input = NextUpContent.Input()
    input.progress.checklist.dismissedAt = Date.now
    input.schoolCount = 1
    input.coachCount = 1
    return input
  }

  private func suggestion(schoolId: String?) -> Suggestion {
    Suggestion(
      id: "s", ruleType: "interaction-gap", message: "Reach out again", urgency: .high, actionType: "log_interaction",
      relatedSchoolId: schoolId, dismissed: false, completed: false, pendingSurface: nil, surfacedAt: nil)
  }

  func test_showsTheDashboardsFirstItem_andTheOneAfterIt() {
    var input = doneSetup
    input.suggestions = [.next("low", urgency: "low"), suggestion(schoolId: "school-1")]
    input.tasks = [.next("t")]
    let items = NextUpContent(input).items

    XCTAssertEqual(update(input), .show(
      step: .init(
        title: "Reach out again", schoolName: "Ridgeline State", why: nil, action: "Log interaction",
        link: URL(string: "recruiting-compass://next-up/log-interaction")!),
      then: "Task t", viewer: .player))
    XCTAssertEqual(items.prefix(2).map(\.title), ["Reach out again", "Task t"])
  }

  func test_aTask_carriesWhyItMatters_andNoSchool() {
    var input = doneSetup
    input.tasks = [.next("t")]
    XCTAssertEqual(update(input), .show(
      step: .init(
        title: "Task t", schoolName: nil, why: "Because", action: "Open task",
        link: URL(string: "recruiting-compass://next-up/timeline?task=t")!),
      then: nil, viewer: .player))
  }

  func test_aSchoolThatIsNotLoaded_isLeftOut() {
    var input = doneSetup
    input.suggestions = [suggestion(schoolId: "other")]
    guard case .show(let step, _, _) = update(input) else { return XCTFail("Expected a step") }
    XCTAssertEqual(step?.title, "Reach out again")
    XCTAssertNil(step?.schoolName)
  }

  func test_aParent_isShownTheAthletesFirstNameOnly() {
    XCTAssertEqual(
      update(doneSetup, isParent: true, athlete: "Sam Rivera"),
      .show(step: nil, then: nil, viewer: .parent(athleteFirstName: "Sam")))
    XCTAssertEqual(
      update(doneSetup, isParent: true), .show(step: nil, then: nil, viewer: .parent(athleteFirstName: nil)))
    XCTAssertEqual(update(doneSetup, athlete: "Sam Rivera"), .show(step: nil, then: nil, viewer: .player))
  }

  func test_whileAnythingIsLoadingOrFailed_theLastSnapshotStays() {
    var base = doneSetup
    base.suggestions = [suggestion(schoolId: nil)]
    let changes: [(String, (inout NextUpContent.Input) -> Void)] = [
      ("suggestions loading", { $0.suggestionsLoad = .loading }),
      ("suggestions failed", { $0.suggestionsLoad = .failed }),
      ("tasks loading", { $0.tasksLoad = .loading }),
      ("tasks failed", { $0.tasksLoad = .failed }),
      ("progress loading", { $0.isProgressLoaded = false })
    ]
    for (name, change) in changes {
      var input = base
      change(&input)
      XCTAssertEqual(update(input), .keep, name)
    }
  }

  func test_setupThatCouldNotBeRead_keepsTheLastSnapshot() {
    XCTAssertEqual(update(.init(countsFailed: true)), .keep)
    XCTAssertEqual(update(.init(progressFailed: true, schoolCount: 1, coachCount: 1)), .keep)
    XCTAssertEqual(update(.init(unreadableSteps: [.firstSchool], schoolCount: 0, coachCount: 1)), .keep)
  }

  func test_stepsHeldBackByTheServer_areNotCalledCaughtUp() {
    XCTAssertEqual(update(doneSetup, queuedCount: 2), .clear)
    XCTAssertEqual(update(doneSetup, queuedCount: 0), .show(step: nil, then: nil, viewer: .player))
  }

  func test_theDevicesSavedCopy_isNotPublishedAsNew() {
    XCTAssertEqual(update(doneSetup, isSavedCopy: true), .keep)
    XCTAssertEqual(update(doneSetup, isSavedCopy: true, queuedCount: 2), .keep)
  }

  func test_aRefusal_clearsWhateverElseIsGoingOn() {
    var failed = doneSetup
    failed.suggestionsLoad = .failed
    var loading = doneSetup
    loading.tasksLoad = .loading

    XCTAssertEqual(update(doneSetup, isAccessRefused: true), .clear)
    XCTAssertEqual(update(doneSetup, isSavedCopy: true, isAccessRefused: true), .clear)
    XCTAssertEqual(update(failed, isAccessRefused: true), .clear)
    XCTAssertEqual(update(loading, isAccessRefused: true), .clear)
  }

  func test_beforeTheAthleteJoins_nothingIsShown() {
    var input = doneSetup
    input.suggestions = [suggestion(schoolId: nil)]
    XCTAssertEqual(update(input, isShown: false), .clear)
  }

  func test_apply_keepsClearsOrSaves() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: "widget-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = WidgetSnapshotStore(directory: directory, reloadWidgets: {})
    let now = Date(timeIntervalSince1970: 1_797_000_000)
    let saved = WidgetSnapshot.nextUp(.init(step: nil, then: nil, viewer: .player, updatedAt: now))

    NextUpWidgetUpdate.show(step: nil, then: nil, viewer: .player).apply(to: store, isSignedIn: true, now: now)
    XCTAssertEqual(store.load(), saved)
    NextUpWidgetUpdate.keep.apply(to: store, isSignedIn: true, now: now)
    XCTAssertEqual(store.load(), saved)
    NextUpWidgetUpdate.clear.apply(to: store, isSignedIn: false, now: now)
    XCTAssertEqual(store.load(), saved)
    NextUpWidgetUpdate.clear.apply(to: store, isSignedIn: true, now: now)
    XCTAssertNil(store.load())
    NextUpWidgetUpdate.show(step: nil, then: nil, viewer: .player).apply(to: store, isSignedIn: false, now: now)
    XCTAssertNil(store.load(), "Signing out must not put a step back")
  }
}
