import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// A removed end time stays removed, and an end after midnight is shown as the day it's saved on (ios#976).
@MainActor
final class EventEndTests: XCTestCase {
  nonisolated deinit {}

  private func at(_ day: String, _ time: String) -> Date {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd HH:mm"
    return formatter.date(from: "\(day) \(time)")!
  }

  private func form(draft: EventDraft? = nil) -> CreateEventViewModel {
    CreateEventViewModel(
      eventsService: MockEventsService(), userId: "user-1", familyUnitId: "fam-1", draft: draft)
  }

  private func request(_ vm: CreateEventViewModel) -> CreateEventRequest {
    CreateEventRequest.from(formData: vm.formData, userId: "user-1", familyUnitId: "fam-1")
  }

  private func lateForm() -> CreateEventViewModel {
    let vm = form()
    vm.handleStartDateChanged(at("2026-12-31", "12:00"))
    vm.handleStartTimeChanged(at("2026-12-31", "23:30"))
    return vm
  }

  // MARK: Removed end time

  func testRemovedEndTime_staysRemovedWhenTheStartMoves() {
    let vm = lateForm()
    vm.formData.endTime = nil
    vm.handleStartTimeChanged(at("2026-12-31", "09:00"))
    XCTAssertNil(vm.formData.endTime)
    XCTAssertNil(request(vm).endTime)
    vm.handleStartTimeChanged(nil)
    vm.handleStartTimeChanged(at("2026-12-31", "10:00"))
    XCTAssertNil(vm.formData.endTime, "switching the start off and on doesn't bring it back")
  }

  func testEndTimeTheFormFilledIn_stillFollowsTheStart() {
    let vm = lateForm()
    vm.handleStartTimeChanged(at("2026-12-31", "09:00"))
    XCTAssertEqual(vm.formData.endTime, at("2026-12-31", "10:00"))
    vm.handleStartTimeChanged(nil)
    XCTAssertNil(vm.formData.endTime)
    vm.handleStartTimeChanged(at("2026-12-31", "14:00"))
    XCTAssertEqual(vm.formData.endTime, at("2026-12-31", "15:00"), "the form emptied it, not the person")
  }

  func testEndTimeRemovedThenSetAgain_isKept() {
    let vm = lateForm()
    vm.formData.endTime = nil
    vm.formData.endTime = at("2026-12-31", "20:00")
    vm.handleStartTimeChanged(at("2026-12-31", "09:00"))
    XCTAssertEqual(vm.formData.endTime, at("2026-12-31", "20:00"))
  }

  // MARK: What is shown is what is saved

  func testLateNight_showsTheNextDayBeforeSaving() {
    let vm = lateForm()
    XCTAssertEqual(vm.rolledEndDay, "2027-01-01")
    XCTAssertEqual(request(vm).endDate, "2027-01-01")
    XCTAssertEqual(vm.shownEndDate, at("2027-01-01", "12:00"))
    XCTAssertEqual(vm.formData.endDate, at("2026-12-31", "12:00"), "the choice itself is left alone")
  }

  func testEndDateSwitchedOff_stillShowsTheNextDayNote() {
    let vm = lateForm()
    vm.formData.endDate = nil
    XCTAssertEqual(vm.rolledEndDay, "2027-01-01")
    XCTAssertNil(vm.shownEndDate)
    XCTAssertEqual(request(vm).endDate, "2027-01-01")
  }

  func testNoRoll_forSameDayTimesOrAChosenLaterDay() {
    let vm = lateForm()
    vm.formData.endTime = vm.formData.startTime
    XCTAssertNil(vm.rolledEndDay, "ending as it starts is not after midnight")
    vm.formData.endTime = at("2026-12-31", "00:30")
    vm.formData.endDate = at("2027-01-02", "12:00")
    XCTAssertNil(vm.rolledEndDay)
    XCTAssertEqual(vm.shownEndDate, at("2027-01-02", "12:00"))
    XCTAssertEqual(request(vm).endDate, "2027-01-02")
  }

  func testRule_needsBothTimesAndCrossesDaylightSavingDays() {
    func rolled(_ start: String, _ startTime: String?, _ endTime: String?) -> String? {
      EventEnd.rolledDay(start: start, end: nil, startTime: startTime, endTime: endTime)
    }
    XCTAssertNil(rolled("2027-03-13", "", "00:30"))
    XCTAssertNil(rolled("2027-03-13", "23:30", ""))
    XCTAssertNil(rolled("2027-03-13", nil, "00:30"))
    XCTAssertNil(rolled("2027-03-13", "23:30", nil))
    XCTAssertNil(rolled("not a day", "23:30", "00:30"))
    // US spring forward and fall back, and a leap day.
    XCTAssertEqual(rolled("2027-03-13", "23:30", "02:30"), "2027-03-14")
    XCTAssertEqual(rolled("2027-03-14", "23:30", "00:30"), "2027-03-15")
    XCTAssertEqual(rolled("2027-11-06", "23:30", "01:30"), "2027-11-07")
    XCTAssertEqual(rolled("2028-02-28", "23:30", "00:30"), "2028-02-29")
  }

  // MARK: Editing

  private func event(
    end endDate: String?, from start: String?, to end: String?
  ) -> FullEvent {
    FullEvent(
      id: "e1", name: "Example showcase", type: "showcase", schoolId: nil, location: nil, address: nil,
      city: nil, state: nil, startDate: "2026-12-31", startTime: start, endDate: endDate, endTime: end,
      checkinTime: nil, url: nil, description: nil, eventSource: nil, cost: nil,
      registered: false, attended: false, performanceNotes: nil, userId: "u1",
      createdAt: "2026-11-01", coachesPresent: nil, updatedAt: "2026-11-01")
  }

  func testOpenAndSaveUnchanged_keepsTheStoredDates() {
    assertUnchanged(end: "2026-12-31", from: "23:30:00", to: "00:30:00") // saved as ending before it starts
    assertUnchanged(end: nil, from: "23:30:00", to: "00:30:00")
    assertUnchanged(end: "2027-01-01", from: "23:30:00", to: "00:30:00") // already crosses midnight
    assertUnchanged(end: "2027-01-03", from: "09:00:00", to: "17:00:00") // several days
    assertUnchanged(end: "2027-01-03", from: "23:30:00", to: "00:30:00")
  }

  private func assertUnchanged(end: String?, from: String, to: String, line: UInt = #line) {
    var data = EditEventData.from(event(end: end, from: from, to: to))
    data.name = "Renamed"
    XCTAssertEqual(data.toUpdateRequest().endDate, end, line: line)
    XCTAssertNil(data.rolledEndDay, line: line)
  }

  func testEditingEachOfTheDatesAndTimes_appliesTheRule() {
    assertRolls("start time") { $0.startTime = "23:45" }
    assertRolls("end time") { $0.endTime = "00:45" }
    assertRolls("end date") { $0.endDate = "" }
    var moved = EditEventData.from(event(end: "2026-12-31", from: "23:30", to: "00:30"))
    moved.startDate = "2027-02-28"
    moved.endDate = "2027-02-28"
    XCTAssertEqual(moved.toUpdateRequest().endDate, "2027-03-01")
    var onlyTheStartDate = EditEventData.from(event(end: nil, from: "23:30", to: "00:30"))
    onlyTheStartDate.startDate = "2027-02-28"
    XCTAssertEqual(onlyTheStartDate.toUpdateRequest().endDate, "2027-03-01")
  }

  private func assertRolls(_ what: String, line: UInt = #line, after edit: (inout EditEventData) -> Void) {
    var data = EditEventData.from(event(end: "2026-12-31", from: "23:30", to: "00:30"))
    edit(&data)
    XCTAssertEqual(data.rolledEndDay, "2027-01-01", what, line: line)
    XCTAssertEqual(data.toUpdateRequest().endDate, "2027-01-01", what, line: line)
  }

  func testEdit_anEndTimeNeverSetOrRemoved_isNotBroughtBackByMovingTheStart() {
    var none = EditEventData.from(event(end: nil, from: "09:00", to: nil))
    none.startTime = "23:30"
    XCTAssertEqual(none.endTime, "")
    XCTAssertNil(none.toUpdateRequest().endTime)
    var removed = EditEventData.from(event(end: nil, from: "09:00", to: "10:00"))
    removed.endTime = ""
    removed.startTime = "23:30"
    XCTAssertNil(removed.toUpdateRequest().endTime)
    XCTAssertNil(removed.rolledEndDay)
  }

  // MARK: VoiceOver

  func testAddForm_announcesTheNextDayWhenItChanges() async throws {
    let vm = form()
    vm.handleStartDateChanged(at("2026-12-31", "12:00"))
    let announcer = MockAccessibilityAnnouncer()
    let window = try hostScreen(
      NavigationStack { CreateEventView(viewModel: vm, onEventCreated: { _ in }) }
        .environment(\.accessibilityAnnouncer, announcer))
    defer { window.isHidden = true }
    await settleScreen()
    XCTAssertEqual(announcer.announcedMessages, [])

    vm.handleStartTimeChanged(at("2026-12-31", "23:30"))
    await settleScreen()
    vm.handleStartDateChanged(at("2027-01-07", "12:00"))
    await settleScreen()
    vm.formData.endTime = nil
    await settleScreen()

    XCTAssertEqual(announcer.announcedMessages, [
      EventEnd.note("2027-01-01"), EventEnd.note("2027-01-08"), "No longer ends the next day"
    ])
  }

  struct EditHost: View {
    let model: Model
    var body: some View {
      @Bindable var model = model
      EditEventSheet(editData: $model.data, isSaving: false, onSave: {}, onCancel: {})
    }
    @Observable final class Model {
      nonisolated deinit {}
      var data = EditEventData()
    }
  }

  func testEditForm_announcesTheNextDayWhenItChanges() async throws {
    let model = EditHost.Model()
    model.data = EditEventData.from(event(end: "2026-12-31", from: "09:00", to: "10:00"))
    let announcer = MockAccessibilityAnnouncer()
    let window = try hostScreen(EditHost(model: model).environment(\.accessibilityAnnouncer, announcer))
    defer { window.isHidden = true }
    await settleScreen()

    model.data.startTime = "23:30"
    await settleScreen()

    XCTAssertEqual(announcer.announcedMessages, [EventEnd.note("2027-01-01")])
    XCTAssertTrue(EventEnd.note("2027-01-01").contains("January 1, 2027"))
  }
}
