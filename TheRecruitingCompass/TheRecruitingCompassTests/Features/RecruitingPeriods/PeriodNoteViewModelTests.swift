import XCTest
@testable import TheRecruitingCompass

/// ios#1061: a note is only ever about the athlete and school on screen, and a failed read means no note.
@MainActor
final class PeriodNoteViewModelTests: XCTestCase {
  nonisolated deinit {}

  private let model = PeriodNoteViewModel()
  private let key = PeriodNoteKey(source: .athlete(userId: "athlete"), schoolId: "s1")

  /// A dead period for a baseball athlete at a Division I school.
  private func service(
    athleteError: Error? = nil, divisionError: Error? = nil, division: String? = "D1",
    reads: Reads = Reads(), gate: AsyncGate? = nil
  ) -> PeriodNoteService {
    let now = DateFormatting.parseDateOnly("2027-01-08") ?? .now
    return PeriodNoteService(
      athleteDetails: { userId in
        reads.add(userId)
        await gate?.wait()
        if let athleteError { throw athleteError }
        var details = PlayerDetails.default
        details.primarySport = "Baseball"
        details.gender = "male"
        return details
      },
      schoolDivision: { schoolId in
        reads.add(schoolId)
        if let divisionError { throw divisionError }
        return division
      },
      now: { now }
    )
  }

  private var note: String? { model.outreachNote(schoolId: "s1") }
  private var visitNote: String? {
    model.eventNote(schoolId: "s1", type: .camp, start: "2027-01-08", end: nil)
  }

  func test_loaded_givesTheNotesForTheAthleteAndSchool() async {
    let reads = Reads()
    await model.load(key, using: service(reads: reads))

    XCTAssertEqual(note?.contains("dead period"), true)
    XCTAssertEqual(visitNote?.contains("dead period"), true)
    XCTAssertEqual(Set(reads.all), ["athlete", "s1"])
  }

  /// Men's and women's basketball are on different calendars, so each day here has a note for one and not the other.
  func test_theAthletesGender_decidesTheCalendar() async {
    let november = "2026-11-10"
    let july = "2027-07-10"
    func camp(_ gender: String?, on day: String) async -> String? {
      var service = service()
      service.athleteDetails = { _ in
        var details = PlayerDetails.default
        details.primarySport = "Basketball"
        details.gender = gender
        return details
      }
      let now = DateFormatting.parseDateOnly("2026-11-01") ?? .now
      service.now = { now }
      await model.load(key, using: service)
      return model.eventNote(schoolId: "s1", type: .camp, start: day, end: nil)
    }

    let womenInNovember = await camp("female", on: november)
    let menInNovember = await camp("male", on: november)
    let womenInJuly = await camp("female", on: july)
    let menInJuly = await camp("male", on: july)
    XCTAssertNil(womenInNovember)
    XCTAssertEqual(menInNovember?.hasPrefix("This school has a dead period from Nov 9 to Nov 12."), true)
    XCTAssertEqual(womenInJuly?.hasPrefix("Coaches can't talk with you in person on Jul 10"), true, womenInJuly ?? "nil")
    XCTAssertNil(menInJuly)
    for day in [november, july] {
      let unknown = await camp(nil, on: day)
      XCTAssertNil(unknown, day)
    }
  }

  func test_beforeLoading_thereIsNoNote() {
    XCTAssertNil(note)
    XCTAssertNil(visitNote)
  }

  func test_aFailedAthleteOrSchoolRead_meansNoNote() async {
    await model.load(key, using: service(athleteError: URLError(.notConnectedToInternet)))
    XCTAssertNil(note)

    await model.load(key, using: service(divisionError: URLError(.badServerResponse)))
    XCTAssertNil(note)
    XCTAssertNil(visitNote)
  }

  func test_aFailedReRead_dropsTheNoteItShowed() async {
    await model.load(key, using: service())
    XCTAssertNotNil(note)

    await model.load(key, using: service(athleteError: URLError(.timedOut)))

    XCTAssertNil(note)
  }

  func test_noDivision_meansNoNote() async {
    for division in [nil, "D3", "NAIA", "JUCO", "made-up"] {
      await model.load(key, using: service(division: division))
      XCTAssertNil(note, division ?? "nil")
      XCTAssertNil(visitNote, division ?? "nil")
    }
  }

  func test_withNoAthleteOrSchool_nothingIsRead() async {
    await model.load(key, using: service())
    for missing in [
      PeriodNoteKey(source: .athlete(userId: nil), schoolId: "s1"),
      PeriodNoteKey(source: .resolving, schoolId: "s1"),
      PeriodNoteKey(source: .unreadable, schoolId: "s1"),
      PeriodNoteKey(source: .athlete(userId: "athlete"), schoolId: nil),
      PeriodNoteKey(source: .athlete(userId: "athlete"), schoolId: "")
    ] {
      let reads = Reads()
      await model.load(missing, using: service(reads: reads))
      XCTAssertEqual(reads.all, [], "\(missing)")
      XCTAssertNil(note, "\(missing)")
    }
  }

  func test_anotherSchool_neverBorrowsTheNote() async {
    await model.load(key, using: service())

    XCTAssertNil(model.outreachNote(schoolId: "s2"))
    XCTAssertNil(model.eventNote(schoolId: nil, type: .camp, start: "2027-01-08", end: nil))
  }

  func test_anotherAthlete_dropsTheNoteWhileTheirsIsRead() async {
    await model.load(key, using: service())
    let gate = AsyncGate(timeout: .seconds(10))
    let reading = Task {
      await model.load(PeriodNoteKey(source: .athlete(userId: "second"), schoolId: "s1"), using: service(gate: gate))
    }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)

    XCTAssertNil(note)

    gate.open()
    await reading.value
    XCTAssertNotNil(note)
  }

  /// The same athlete and school read again, as when the screen comes back: the note doesn't blink out.
  func test_aReRead_keepsTheNoteUntilTheAnswerArrives() async {
    await model.load(key, using: service())
    let gate = AsyncGate(timeout: .seconds(10))
    let reading = Task { await model.load(key, using: service(gate: gate)) }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)

    XCTAssertNotNil(note)

    gate.open()
    await reading.value
  }

  /// The screen going away cancels the read: whatever comes back changes nothing.
  func test_aCancelledRead_changesNothing() async {
    for (error, division) in [(URLError(.cancelled) as Error?, "D1"), (nil, "D3")] {
      await model.load(key, using: service())
      let gate = AsyncGate(timeout: .seconds(10))
      let reading = Task {
        await model.load(key, using: service(athleteError: error, division: division, gate: gate))
      }
      let entered = await gate.untilEntered()
      XCTAssertTrue(entered)

      reading.cancel()
      gate.open()
      await reading.value

      XCTAssertNotNil(note, "\(String(describing: error)) \(division)")
    }
  }

  func test_aSlowEarlierAnswer_doesNotReplaceANewerOne() async {
    for earlierFails in [false, true] {
      let gate = AsyncGate(timeout: .seconds(10))
      let error: Error? = earlierFails ? URLError(.timedOut) : nil
      let earlier = Task {
        await model.load(key, using: service(athleteError: error, division: "D3", gate: gate))
      }
      let entered = await gate.untilEntered()
      XCTAssertTrue(entered)
      await model.load(key, using: service())

      gate.open()
      await earlier.value

      XCTAssertNotNil(note, "earlier fails: \(earlierFails)")
    }
  }
}

private final class Reads: @unchecked Sendable {
  private let lock = NSLock()
  private var ids: [String] = []

  var all: [String] { lock.withLock { ids } }

  func add(_ id: String) { lock.withLock { ids.append(id) } }
}
