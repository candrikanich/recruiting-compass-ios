import XCTest
@testable import TheRecruitingCompass

/// ios#1060: whose details the card reads, and that nothing carries from one athlete to another.
@MainActor
final class RecruitingPeriodCardViewModelTests: XCTestCase {
  nonisolated deinit {}

  private let preferences = PeriodPreferences()
  private let rulesReads = Counter()

  private lazy var model = makeModel()

  private func makeModel() -> RecruitingPeriodCardViewModel {
    RecruitingPeriodCardViewModel(
      preferenceService: preferences,
      makeContactWindowService: { [rulesReads] in
        ContactWindowServiceImpl(fetch: {
          rulesReads.add()
          return []
        })
      })
  }

  private let first = PeriodAthleteSource.athlete(userId: "first")
  private let second = PeriodAthleteSource.athlete(userId: "second")
  private let baseball = PeriodAthlete(sport: "Baseball", gender: "male", graduationYear: 2029)
  private let softball = PeriodAthlete(sport: "Softball", gender: "female", graduationYear: 2029)

  override func setUp() {
    super.setUp()
    preferences.athletes = ["first": baseball, "second": softball]
  }

  // MARK: - Whose details

  private func resolve(
    role: UserRole?, selected: String?, membership: FamilyMembershipStatus = .member, failed: Bool = false
  ) -> PeriodAthleteSource {
    PeriodAthleteSource.resolve(
      role: role, ownId: "me", selectedAthleteUserId: selected, membership: membership, didFamilyReadFail: failed)
  }

  func test_anAthleteReadsTheirOwnDetails() {
    XCTAssertEqual(resolve(role: .player, selected: nil, membership: .unknown, failed: true), .athlete(userId: "me"))
  }

  func test_aParentReadsTheSelectedAthlete_neverThemselves() {
    XCTAssertEqual(resolve(role: .parent, selected: "first"), .athlete(userId: "first"))
    XCTAssertEqual(resolve(role: .parent, selected: nil), .athlete(userId: nil))
    XCTAssertEqual(resolve(role: nil, selected: nil), .athlete(userId: nil))
  }

  func test_aFamilyNotReadYet_isNotTakenAsNoAthlete() {
    XCTAssertEqual(resolve(role: .parent, selected: nil, membership: .unknown), .resolving)
    XCTAssertEqual(resolve(role: .parent, selected: nil, membership: .unknown, failed: true), .unreadable)
    XCTAssertEqual(resolve(role: .parent, selected: nil, failed: true), .unreadable)
    XCTAssertEqual(model.phase(for: .resolving), .loading)
    XCTAssertEqual(model.phase(for: .unreadable), .failed)
  }

  // MARK: - Loading

  func test_loadReadsTheAthletesDetails() async {
    XCTAssertEqual(model.phase(for: first), .loading)

    await model.load(first)

    XCTAssertEqual(model.phase(for: first), .loaded(baseball, []))
    XCTAssertEqual(preferences.requested, ["first"])
  }

  func test_noAthlete_readsNothing() async {
    await model.load(.athlete(userId: nil))

    XCTAssertEqual(model.phase(for: .athlete(userId: nil)), .loaded(PeriodAthlete(), []))
    XCTAssertEqual(preferences.requested, [])
    XCTAssertEqual(rulesReads.count, 0)
  }

  func test_aFailedRead_saysSo_andTryingAgainReadsEverythingAgain() async {
    preferences.isFailing = true
    await model.load(first)
    XCTAssertEqual(model.phase(for: first), .failed)

    preferences.isFailing = false
    await model.load(first)

    XCTAssertEqual(model.phase(for: first), .loaded(baseball, []))
    XCTAssertEqual(rulesReads.count, 2, "a failed rules read must not be cached into the retry")
  }

  func test_tryingAgain_showsLoadingWhileItReads() async {
    preferences.isFailing = true
    await model.load(first)
    preferences.isFailing = false
    let gate = AsyncGate()
    preferences.gate = gate
    let retry = Task { await model.load(first) }
    let isHeld = await gate.untilEntered()
    XCTAssertTrue(isHeld)

    XCTAssertEqual(model.phase(for: first), .loading)

    gate.open()
    await retry.value
  }

  func test_aFailedRefresh_keepsWhatThisAthleteShowed() async {
    await model.load(first)
    preferences.isFailing = true

    await model.load(first)

    XCTAssertEqual(model.phase(for: first), .loaded(baseball, []))
  }

  /// The athlete may have just saved a sport, so "we need the athlete's sport" can no longer be trusted.
  func test_aFailedRefreshWithoutAUsableSport_saysTheLoadFailed() async {
    for sport in [nil, "Quidditch"] {
      preferences.isFailing = false
      preferences.athletes["first"] = PeriodAthlete(sport: sport, gender: "male", graduationYear: 2029)
      await model.load(first)
      preferences.isFailing = true

      await model.load(first)

      XCTAssertEqual(model.phase(for: first), .failed, sport ?? "no sport")
    }
  }

  func test_anotherAthletesDetails_areNeverShown() async {
    await model.load(first)

    XCTAssertEqual(model.phase(for: second), .loading, "before the second read starts")

    preferences.isFailing = true
    await model.load(second)
    XCTAssertEqual(model.phase(for: second), .failed, "a failure must not fall back to the first athlete")
  }

  func test_aLateAnswerForTheFirstAthlete_doesNotReplaceTheSecond() async {
    let gate = AsyncGate(blockedEntries: 1)
    preferences.gate = gate
    let slow = Task { await model.load(first) }
    let isHeld = await gate.untilEntered()
    XCTAssertTrue(isHeld)

    await model.load(second)
    gate.open()
    await slow.value

    XCTAssertEqual(model.phase(for: second), .loaded(softball, []))
    XCTAssertEqual(model.phase(for: first), .loading)
  }

  /// The second read is still in flight, so nothing but the request check keeps the first failure off screen.
  func test_aLateFailureForTheFirstAthlete_doesNotReplaceTheSecond() async {
    let firstGate = AsyncGate()
    let secondGate = AsyncGate()
    preferences.gates = ["first": firstGate, "second": secondGate]
    preferences.failingUsers = ["first"]
    let slow = Task { await model.load(first) }
    let isFirstHeld = await firstGate.untilEntered()
    XCTAssertTrue(isFirstHeld)
    let next = Task { await model.load(second) }
    let isSecondHeld = await secondGate.untilEntered()
    XCTAssertTrue(isSecondHeld)

    firstGate.open()
    await slow.value
    XCTAssertEqual(model.phase(for: second), .loading)

    secondGate.open()
    await next.value
    XCTAssertEqual(model.phase(for: second), .loaded(softball, []))
  }

  func test_aCancelledRead_isNotAFailure() async {
    let gate = AsyncGate()
    preferences.gate = gate
    preferences.isFailing = true
    let load = Task { await model.load(first) }
    let isHeld = await gate.untilEntered()
    XCTAssertTrue(isHeld)

    load.cancel()
    gate.open()
    await load.value

    XCTAssertEqual(model.phase(for: first), .loading)
  }

  // MARK: - Cancelled and overlapping reads

  /// A held read of the first athlete, returned once it is waiting at its gate.
  private func heldRead(_ gate: AsyncGate) async -> Task<Void, Never> {
    preferences.gate = gate
    let read = Task { await model.load(first) }
    let isHeld = await gate.untilEntered()
    XCTAssertTrue(isHeld)
    return read
  }

  func test_readingAgain_keepsTheCardOnScreen() async {
    await model.load(first)
    let gate = AsyncGate()
    let read = await heldRead(gate)

    XCTAssertEqual(model.phase(for: first), .loaded(baseball, []))

    gate.open()
    await read.value
  }

  func test_whileTheSecondAthleteIsRead_theFirstAthletesCardIsNotShown() async {
    await model.load(first)
    let gate = AsyncGate()
    preferences.gate = gate
    let read = Task { await model.load(second) }
    let isHeld = await gate.untilEntered()
    XCTAssertTrue(isHeld)

    XCTAssertEqual(model.phase(for: second), .loading)

    gate.open()
    await read.value
  }

  func test_aCancelledTryAgain_putsBackTheFailure() async {
    for retryFails in [false, true] {
      preferences.isFailing = true
      await model.load(first)
      preferences.isFailing = retryFails
      let gate = AsyncGate()
      let retry = await heldRead(gate)
      XCTAssertEqual(model.phase(for: first), .loading, "retry fails: \(retryFails)")

      retry.cancel()
      gate.open()
      await retry.value

      XCTAssertEqual(model.phase(for: first), .failed, "retry fails: \(retryFails)")
    }
  }

  func test_aCancelledRead_doesNotStopAnEarlierOneFromAnswering() async {
    for startsFailed in [true, false] {
      let model = makeModel()
      if startsFailed {
        preferences.isFailing = true
        await model.load(first)
        preferences.isFailing = false
      }
      let gate = AsyncGate(blockedEntries: 1)
      preferences.gate = gate
      let earlier = Task { await model.load(first) }
      let isHeld = await gate.untilEntered()
      XCTAssertTrue(isHeld)
      let later = Task { await model.load(first) }
      later.cancel()
      await later.value
      XCTAssertEqual(model.phase(for: first), .loading, "the earlier read is still running")

      gate.open()
      await earlier.value

      XCTAssertEqual(model.phase(for: first), .loaded(baseball, []), "started failed: \(startsFailed)")
    }
  }

  func test_anOlderAnswer_doesNotReplaceANewerOne() async {
    let gate = AsyncGate(blockedEntries: 1)
    let older = await heldRead(gate)
    preferences.athletes["first"] = softball
    await model.load(first)

    gate.open()
    await older.value

    XCTAssertEqual(model.phase(for: first), .loaded(softball, []))
  }

  /// A failed refresh keeps the card, and still counts as the newer answer.
  func test_anOlderAnswer_doesNotReplaceTheCardANewerFailedReadKept() async {
    await model.load(first)
    preferences.athletes["first"] = softball
    let gate = AsyncGate(blockedEntries: 1)
    let older = await heldRead(gate)
    preferences.isFailing = true
    await model.load(first)

    gate.open()
    await older.value

    XCTAssertEqual(model.phase(for: first), .loaded(baseball, []))
  }

  func test_aNewerFailure_showsWhileAnOlderReadIsStillRunning() async {
    let gate = AsyncGate(blockedEntries: 1)
    let older = await heldRead(gate)
    preferences.isFailing = true

    await model.load(first)

    XCTAssertEqual(model.phase(for: first), .failed)
    gate.open()
    await older.value
    XCTAssertEqual(model.phase(for: first), .failed, "an older answer must not replace the newer one")
  }

  func test_aLateAnswerForTheFirstAthlete_isNotShownWhileTheSecondIsStillReading() async {
    let firstGate = AsyncGate()
    let secondGate = AsyncGate()
    preferences.gates = ["first": firstGate, "second": secondGate]
    let slow = Task { await model.load(first) }
    let isFirstHeld = await firstGate.untilEntered()
    XCTAssertTrue(isFirstHeld)
    let next = Task { await model.load(second) }
    let isSecondHeld = await secondGate.untilEntered()
    XCTAssertTrue(isSecondHeld)

    firstGate.open()
    await slow.value

    XCTAssertEqual(model.phase(for: second), .loading)
    secondGate.open()
    await next.value
    XCTAssertEqual(model.phase(for: second), .loaded(softball, []))
  }

  // MARK: - Picks

  private func pick() {
    model.pickedGender = "female"
    model.pickedSubdivision = .FCS
  }

  private func assertPicksCleared(_ note: String, line: UInt = #line) {
    XCTAssertNil(model.pickedGender, note, line: line)
    XCTAssertNil(model.pickedSubdivision, note, line: line)
  }

  func test_picksAreNotCarriedToAnotherAthlete() async {
    preferences.athletes["second"] = baseball
    await model.load(first)
    pick()

    await model.load(second)

    assertPicksCleared("same sport and gender, different athlete")
  }

  func test_picksSurviveReadingTheSameDetailsAgain() async {
    await model.load(first)
    pick()

    await model.load(first)

    XCTAssertEqual(model.pickedGender, "female")
    XCTAssertEqual(model.pickedSubdivision, .FCS)
  }

  func test_picksAreDroppedWhenTheSavedSportChanges() async {
    await model.load(first)
    pick()
    preferences.athletes["first"] = PeriodAthlete(sport: "Football", gender: "male", graduationYear: 2029)

    await model.load(first)

    assertPicksCleared("sport")
  }

  func test_picksAreDroppedWhenTheSavedGenderChanges() async {
    await model.load(first)
    pick()
    preferences.athletes["first"] = PeriodAthlete(sport: "Baseball", gender: nil, graduationYear: 2029)

    await model.load(first)

    assertPicksCleared("gender")
  }
}

private final class Counter: @unchecked Sendable {
  private let lock = NSLock()
  private var value = 0
  var count: Int { lock.withLock { value } }
  func add() { lock.withLock { value += 1 } }
}

private final class PeriodPreferences: PreferenceManaging, @unchecked Sendable {
  var athletes: [String: PeriodAthlete] = [:]
  var isFailing = false
  var failingUsers: Set<String> = []
  var gate: AsyncGate?
  var gates: [String: AsyncGate] = [:]
  private(set) var requested: [String?] = []

  @MainActor
  func fetchPreferences<T: Codable>(category: PreferenceCategory, userId: String?) async throws -> T? {
    requested.append(userId)
    // As the server had it when asked, however long the read is then held.
    let fails = isFailing || failingUsers.contains(userId ?? "")
    let stored = athletes[userId ?? ""]
    await (gates[userId ?? ""] ?? gate)?.wait()
    if fails { throw URLError(.notConnectedToInternet) }
    guard let athlete = stored else { return nil }
    var details = PlayerDetails.default
    details.primarySport = athlete.sport
    details.gender = athlete.gender
    details.graduationYear = athlete.graduationYear
    return details as? T
  }

  func savePreferences<T: Codable>(category: PreferenceCategory, userId: String?, data: T) async throws -> T { data }

  func deletePreferences(category: PreferenceCategory) async throws {}
}
