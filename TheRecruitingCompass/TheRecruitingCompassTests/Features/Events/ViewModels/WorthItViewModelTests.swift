import Supabase
import XCTest
@testable import TheRecruitingCompass

@MainActor
final class WorthItViewModelTests: XCTestCase {
  nonisolated deinit {}

  private let service = MockWorthItService()

  private func loaded(familyUnitId: String? = "f1") async -> WorthItViewModel {
    let sut = WorthItViewModel(event: .demo(startDate: "2027-06-12", familyUnitId: familyUnitId), service: service)
    await sut.load()
    return sut
  }

  func test_questionsAndKeys_matchWeb() {
    XCTAssertEqual(WorthItQuestion.allCases.map(\.rawValue), ["coaches", "level", "ready", "cost", "alternatives"])
    XCTAssertEqual(WorthItQuestion.allCases.map(\.question), [
      "Are coaches from your target schools confirmed, or only advertised?",
      "Does the level fit where you are right now?",
      "Are your numbers and video ready to be seen?",
      "What will it cost in total, including travel?",
      "Would a school's own camp, or your regular team or travel play, serve you better?"
    ])
    XCTAssertEqual(["showcase", "camp", "tournament", "game", "official_visit"].map(WorthIt.isAsked), [true, true, true, false, false])
  }

  func test_save_trims_keepsOtherAnswersAndKeysFromANewerApp_inTheEventsFamily() async {
    service.column = ["level": "Yes", "from_a_newer_app": ["a": 1]]
    let sut = await loaded()
    XCTAssertEqual(sut.saved, [.level: "Yes"])
    sut.type("  About $400 \n", for: .cost)
    let isSaved = await sut.save()
    XCTAssertTrue(isSaved)
    XCTAssertEqual(service.column, ["level": "Yes", "from_a_newer_app": ["a": 1], "cost": "About $400"])
    XCTAssertFalse(sut.isChanged)
    XCTAssertEqual(service.familyIds, ["f1"])
  }

  func test_clearingTheOnlyAnswer_savesNothingLeft() async {
    service.column = ["cost": "About $400"]
    let sut = await loaded()
    sut.type(" ", for: .cost)
    let isSaved = await sut.save()
    XCTAssertTrue(isSaved)
    XCTAssertNil(service.column)
    XCTAssertEqual(sut.saved, [:])
  }

  func test_clearingOneAnswer_removesItsKey_andKeepsTheRest() {
    XCTAssertEqual(WorthIt.merged([.cost: ""], into: ["cost": "About $400", "level": "Yes"]), ["level": "Yes"])
  }

  func test_relativesAnswerToAnotherQuestion_savedMidway_isKept() async {
    let sut = await loaded()
    sut.type("Yes", for: .level)
    service.beforeSave = { service in
      service.beforeSave = nil
      service.relativeSaves(["cost": "$200"])
    }
    let isSaved = await sut.save()
    XCTAssertTrue(isSaved)
    XCTAssertEqual(service.column, ["cost": "$200", "level": "Yes"])
    XCTAssertEqual(service.saveCount, 2)
  }

  func test_relativesAnswerToTheSameQuestion_stopsTheSave_andEitherCanWin() async {
    let sut = await loaded()
    sut.type("$400", for: .cost)
    service.relativeSaves(["cost": "$200"])
    let isSaved = await sut.save()
    XCTAssertFalse(isSaved)
    XCTAssertEqual(service.saveCount, 0)
    XCTAssertEqual(sut.conflicts, [.cost])
    XCTAssertEqual(sut.saved[.cost], "$200")
    XCTAssertEqual(sut.typed[.cost], "$400")

    let isReplaced = await sut.save()
    XCTAssertTrue(isReplaced)
    XCTAssertEqual(service.column, ["cost": "$400"])

    sut.type("$450", for: .cost)
    service.relativeSaves(["cost": "$300"])
    _ = await sut.save()
    sut.useTheirs(.cost)
    XCTAssertEqual(sut.typed[.cost], "$300")
    XCTAssertTrue(sut.conflicts.isEmpty)
    XCTAssertFalse(sut.isChanged)
  }

  func test_sameAnswerFromBoth_isNotAConflict() async {
    let sut = await loaded()
    sut.type("$400", for: .cost)
    service.relativeSaves(["cost": "$400"])
    let isSaved = await sut.save()
    XCTAssertTrue(isSaved)
  }

  func test_failedSave_keepsWhatWasTyped_andARetrySaves() async {
    let sut = await loaded()
    sut.type("$400", for: .cost)
    service.saveError = URLError(.notConnectedToInternet)
    let isSaved = await sut.save()
    XCTAssertFalse(isSaved)
    XCTAssertTrue(sut.didFail)
    XCTAssertEqual(sut.typed[.cost], "$400")
    XCTAssertFalse(sut.isSaving)

    service.saveError = nil
    let isRetried = await sut.save()
    XCTAssertTrue(isRetried)
    XCTAssertFalse(sut.didFail)
  }

  func test_saveThatNeverLands_givesUpAndSaysSo() async {
    let sut = await loaded()
    service.refusesQuietly = true
    sut.type("$400", for: .cost)
    let isSaved = await sut.save()
    XCTAssertFalse(isSaved)
    XCTAssertEqual(service.saveCount, 3)
    XCTAssertTrue(sut.didFail)
  }

  func test_readOnlyPlan_sendsNothing_andShowsTheNotice() async {
    let sut = await loaded()
    sut.writeGate.isReadOnly = { true }
    sut.type("$400", for: .cost)
    let isSaved = await sut.save()
    XCTAssertFalse(isSaved)
    XCTAssertEqual(service.saveCount, 0)
    XCTAssertTrue(sut.writeGate.isShowingNotice)
    XCTAssertFalse(sut.didFail)
    XCTAssertEqual(sut.typed[.cost], "$400")
  }

  func test_failedLoad_canBeTriedAgain_andLoadingTwiceKeepsWhatWasTyped() async {
    service.fetchError = URLError(.timedOut)
    let sut = await loaded()
    XCTAssertEqual(sut.state, .failed)
    service.fetchError = nil
    await sut.load()
    XCTAssertEqual(sut.state, .ready)
    sut.type("$400", for: .cost)
    await sut.load()
    XCTAssertEqual(sut.typed[.cost], "$400")
  }

  func test_eventWithoutAFamily_failsWithoutAskingTheServer() async {
    let sut = await loaded(familyUnitId: nil)
    XCTAssertEqual(sut.state, .failed)
    XCTAssertTrue(service.familyIds.isEmpty)
  }

  func test_oddSavedValues_areLeftOut_andLongAnswersAreCutToWebsLimit() async {
    service.column = ["cost": 400, "level": "", "ready": "Yes"]
    let sut = await loaded()
    XCTAssertEqual(sut.saved, [.ready: "Yes"])
    sut.type(String(repeating: "\u{1F600}", count: 600), for: .cost)
    XCTAssertEqual(sut.typed[.cost]?.utf16.count, 1000)
  }
}
