import XCTest
@testable import TheRecruitingCompass

@MainActor
final class ParentPlaybookViewModelTests: XCTestCase {
  private var service = FakeParentPlaybookService()

  override func setUp() async throws {
    service = FakeParentPlaybookService()
    service.answerTips = { [FakeParentPlaybookService.tip("t1"), FakeParentPlaybookService.tip("t2")] }
  }

  private func makeViewModel() -> ParentPlaybookViewModel {
    ParentPlaybookViewModel(service: service, reportFailure: { _ in })
  }

  private var twoTips: ParentPlaybookViewModel.TipsState {
    .loaded([FakeParentPlaybookService.tip("t1"), FakeParentPlaybookService.tip("t2")])
  }

  func test_beforeLoading_theListIsLoading_andTheSwitchIsUnknown() {
    let viewModel = makeViewModel()

    XCTAssertEqual(viewModel.tips, .loading)
    XCTAssertNil(viewModel.tipsOn)
    XCTAssertNil(viewModel.settingFailure)
  }

  func test_load_showsTheTipsInOrder_andTheSetting() async {
    service.answerTipsOn = { false }
    let viewModel = makeViewModel()
    await viewModel.load()

    XCTAssertEqual(viewModel.tips, twoTips)
    XCTAssertEqual(viewModel.tipsOn, false)
  }

  func test_aMissingListRoute_isAFailure_thatTryAgainRecovers_andTheSwitchStillWorks() async {
    service.answerTips = { throw ParentPlaybookError.server(404) }
    let viewModel = makeViewModel()
    await viewModel.load()

    XCTAssertEqual(viewModel.tips, .failed)
    XCTAssertEqual(viewModel.tipsOn, true)

    service.answerTips = { [FakeParentPlaybookService.tip("t1"), FakeParentPlaybookService.tip("t2")] }
    await viewModel.loadTips()
    XCTAssertEqual(viewModel.tips, twoTips)
  }

  func test_anEmptyList_isAFailureRatherThanABlankScreen() async {
    service.answerTips = { [] }
    let viewModel = makeViewModel()
    await viewModel.load()

    XCTAssertEqual(viewModel.tips, .failed)
  }

  func test_aFailedRefresh_keepsTheListOnScreen() async {
    let viewModel = makeViewModel()
    await viewModel.load()
    service.answerTips = { throw ParentPlaybookError.server(500) }
    await viewModel.loadTips()

    XCTAssertEqual(viewModel.tips, twoTips)
  }

  func test_aSettingThatCannotLoad_isNotGuessed() async {
    service.answerTipsOn = { throw ParentPlaybookError.server(500) }
    let viewModel = makeViewModel()
    await viewModel.load()

    XCTAssertNil(viewModel.tipsOn)
    XCTAssertEqual(viewModel.settingFailure, .load)
    await viewModel.setTipsOn(false)
    XCTAssertTrue(service.saved.isEmpty)

    service.answerTipsOn = { true }
    await viewModel.loadSetting()
    XCTAssertEqual(viewModel.tipsOn, true)
    XCTAssertNil(viewModel.settingFailure)
  }

  func test_switching_savesTheNewValue() async {
    let viewModel = makeViewModel()
    await viewModel.load()
    await viewModel.setTipsOn(false)

    XCTAssertEqual(service.saved, [false])
    XCTAssertEqual(viewModel.tipsOn, false)
    XCTAssertFalse(viewModel.isSaving)
  }

  func test_aFailedSave_putsTheSwitchBack_saysSo_andCanBeTriedAgain() async {
    service.answerSave = { throw ParentPlaybookError.server(500) }
    let viewModel = makeViewModel()
    await viewModel.load()
    await viewModel.setTipsOn(false)

    XCTAssertEqual(viewModel.tipsOn, true)
    XCTAssertEqual(viewModel.settingFailure, .save)
    XCTAssertFalse(viewModel.isSaving)

    service.answerSave = {}
    await viewModel.setTipsOn(false)
    XCTAssertEqual(viewModel.tipsOn, false)
    XCTAssertNil(viewModel.settingFailure)
  }

  func test_whileSaving_anotherChangeOrReadIsIgnored() async {
    let gate = AsyncGate()
    service.answerSave = { await gate.wait() }
    let viewModel = makeViewModel()
    await viewModel.load()
    let saving = Task { await viewModel.setTipsOn(false) }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)

    XCTAssertTrue(viewModel.isSaving)
    XCTAssertEqual(viewModel.tipsOn, false, "the switch moves at once")
    await viewModel.setTipsOn(true)
    await viewModel.loadSetting()
    XCTAssertEqual(service.saved, [false])
    XCTAssertEqual(viewModel.tipsOn, false)
    gate.open()
    await saving.value
  }

  func test_aReadThatAnswersDuringASave_doesNotUndoIt() async {
    let viewModel = makeViewModel()
    await viewModel.load()
    let read = AsyncGate()
    let save = AsyncGate()
    service.answerTipsOn = {
      await read.wait()
      return true
    }
    service.answerSave = { await save.wait() }
    let reading = Task { await viewModel.loadSetting() }
    let readEntered = await read.untilEntered()
    XCTAssertTrue(readEntered)
    let saving = Task { await viewModel.setTipsOn(false) }
    let saveEntered = await save.untilEntered()
    XCTAssertTrue(saveEntered)
    read.open()
    await reading.value

    XCTAssertEqual(viewModel.tipsOn, false)
    save.open()
    await saving.value
  }

  /// Starts a read, held by the returned gate, that will answer `true`.
  private func heldRead(on viewModel: ParentPlaybookViewModel) async -> (AsyncGate, Task<Void, Never>) {
    let gate = AsyncGate()
    service.answerTipsOn = {
      await gate.wait()
      return true
    }
    let reading = Task { await viewModel.loadSetting() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    return (gate, reading)
  }

  func test_aReadThatAnswersAfterALaterSaveFinished_doesNotUndoIt() async {
    let viewModel = makeViewModel()
    await viewModel.load()
    let (gate, reading) = await heldRead(on: viewModel)
    await viewModel.setTipsOn(false)
    gate.open()
    await reading.value

    XCTAssertEqual(viewModel.tipsOn, false)
  }

  func test_aReadThatAnswersAfterALaterSaveFailed_keepsTheFailureOnScreen() async {
    service.answerSave = { throw ParentPlaybookError.server(500) }
    let viewModel = makeViewModel()
    await viewModel.load()
    let (gate, reading) = await heldRead(on: viewModel)
    await viewModel.setTipsOn(false)
    gate.open()
    await reading.value

    XCTAssertEqual(viewModel.tipsOn, true)
    XCTAssertEqual(viewModel.settingFailure, .save)
  }
}
