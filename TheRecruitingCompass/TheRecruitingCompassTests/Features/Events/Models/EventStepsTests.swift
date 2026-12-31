import XCTest
@testable import TheRecruitingCompass

private struct StepFixture: Decodable {
  struct Event: Decodable {
    let type, startDate: String
    let endDate, addedOn: String?
  }
  struct Saved: Decodable {
    let stepKey, status, dueOn: String
  }
  struct Expected: Decodable, Equatable {
    let key, status, dueOn: String
    let sendBy: String?
    let isOverdue: Bool
  }
  struct Case: Decodable {
    let name: String
    let event: Event
    let progress: [Saved]
    let today: String
    let expected: [Expected]
  }
  let cases: [Case]
}

/// Runs the same cases as web's `steps.spec.ts`, so both apps give a family the same dates.
final class EventStepsTests: XCTestCase {
  nonisolated deinit {}

  private func record(_ key: String, _ status: EventStepStatus = .completed, due: String = "2027-05-22") -> EventStepRecord {
    EventStepRecord(stepKey: key, status: status, dueOn: due)
  }

  private func showcase(start: String = "2027-06-12", createdAt: String = "2027-05-01T12:00:00Z") -> FullEvent {
    .demo(startDate: start, createdAt: createdAt)
  }

  func test_sharedCases_giveTheSameStepsAsWeb() throws {
    let url = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: "event-step-cases", withExtension: "json"),
      "event-step-cases.json missing from the test bundle")
    let cases = try JSONDecoder().decode(StepFixture.self, from: Data(contentsOf: url)).cases
    XCTAssertGreaterThan(cases.count, 8)

    for testCase in cases {
      let steps = EventSteps.build(
        for: .init(
          type: testCase.event.type, startDate: testCase.event.startDate, endDate: testCase.event.endDate,
          addedOn: testCase.event.addedOn),
        progress: try testCase.progress.map {
          record($0.stepKey, try XCTUnwrap(EventStepStatus(rawValue: $0.status)), due: $0.dueOn)
        },
        today: testCase.today)
      XCTAssertEqual(
        steps.map {
          .init(key: $0.key, status: $0.status?.rawValue ?? "open", dueOn: $0.dueOn, sendBy: $0.sendBy, isOverdue: $0.isOverdue)
        },
        testCase.expected, testCase.name)
    }
  }

  func test_content_hasFourUniqueSteps_forCampsAndShowcasesOnly() throws {
    let content = try XCTUnwrap(EventSteps.content, "event-steps.json is missing or broken")
    XCTAssertEqual(
      content.steps.map(\.key), ["plan_schools_and_invites", "send_schedule_and_logistics", "get_ready", "log_and_follow_up"])
    XCTAssertTrue(content.steps.allSatisfy { !$0.title.isEmpty && !$0.items.isEmpty })
    XCTAssertEqual(EventType.allCases.filter { EventSteps.exist(forEventType: $0.rawValue) }, [.showcase, .camp])
    XCTAssertFalse(EventSteps.exist(forEventType: "a_new_type"))
  }

  func test_movingTheEvent_movesOpenSteps_andLeavesFinishedOnesAlone() {
    let saved = [record("plan_schools_and_invites")]
    let before = showcase().steps(progress: saved, today: "2027-05-23")
    let after = showcase(start: "2027-06-19").steps(progress: saved, today: "2027-05-23")
    XCTAssertEqual(before.map(\.dueOn), ["2027-05-22", "2027-06-05", "2027-06-11", "2027-06-14"])
    XCTAssertEqual(after.map(\.dueOn), ["2027-05-22", "2027-06-12", "2027-06-18", "2027-06-21"])
    XCTAssertEqual(before.map(\.key), after.map(\.key))
  }

  /// The timestamps Postgres really sends. If one didn't parse, a late event would look overdue at once.
  func test_lateEvent_isNeverDueBeforeItWasAdded_howeverTheTimeIsWritten() {
    for suffix in ["Z", "+00:00", ".123456+00:00", ".12+00:00"] {
      let createdAt = "2027-06-10T12:00:00" + suffix
      let steps = showcase(createdAt: createdAt).steps(progress: [], today: "2027-06-10")
      XCTAssertEqual(steps.first?.dueOn, "2027-06-10", createdAt)
      XCTAssertFalse(steps.contains(where: \.isOverdue), createdAt)
    }
  }

  func test_preparation_cantBeUndoneOnceTheEventStarts() {
    let saved = [record("get_ready"), record("log_and_follow_up")]
    let undoable = { (today: String) in
      self.showcase().steps(progress: saved, today: today).filter(\.canUndo).map(\.key)
    }
    XCTAssertEqual(undoable("2027-06-11"), ["get_ready", "log_and_follow_up"])
    XCTAssertEqual(undoable("2027-06-12"), ["log_and_follow_up"])
  }

  func test_newServerValues_decode_andAStepSavedThatWayIsNotOpen() throws {
    let json = #"[{"step_key":"get_ready","status":"delegated","due_on":"2027-06-11","extra":1},"#
      + #"{"step_key":"a_new_step","status":"completed","due_on":"2027-06-11"}]"#
    let rows = try JSONDecoder().decode([EventStepRecord].self, from: Data(json.utf8))
    XCTAssertEqual(rows.map(\.status), [.unknown, .completed])
    let steps = showcase().steps(progress: rows, today: "2027-05-02")
    XCTAssertEqual(steps.count, 4)
    XCTAssertEqual(steps.first { $0.key == "get_ready" }?.isOpen, false)
  }

  func test_aDateThatCantBeRead_givesNoSteps() {
    XCTAssertTrue(showcase(start: "soon").steps(progress: [], today: "2027-05-02").isEmpty)
  }

  func test_event_readsItsFamily_andCopesWithoutOne() throws {
    let saved = FullEvent.demo(startDate: "2027-06-12", familyUnitId: "f1")
    let event = try JSONDecoder().decode(FullEvent.self, from: JSONEncoder().encode(saved))
    XCTAssertEqual(event.familyUnitId, "f1")
    let without = try JSONDecoder().decode(FullEvent.self, from: JSONEncoder().encode(FullEvent.demo(startDate: "2027-06-12")))
    XCTAssertNil(without.familyUnitId)
  }
}
