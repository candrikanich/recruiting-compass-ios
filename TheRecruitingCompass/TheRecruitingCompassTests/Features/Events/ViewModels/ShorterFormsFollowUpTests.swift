import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// Follow-ups to the shorter forms (ios#933).
@MainActor
final class ShorterFormsFollowUpTests: XCTestCase {
  nonisolated deinit {}

  private func schoolForm() -> AddSchoolViewModel {
    let vm = AddSchoolViewModel(schoolsService: MockSchoolsService(), familyUnitId: "fam-1", userId: "user-1")
    vm.formState.name = "Forms College"
    return vm
  }

  private func coachForm() -> AddCoachViewModel {
    let vm = AddCoachViewModel(coachesService: MockCoachesService(), familyUnitId: "fam-1", userId: "user-1")
    vm.formState.selectedSchoolId = "s1"
    vm.formState.role = .head
    vm.formState.firstName = "Jo"
    vm.formState.lastName = "Hale"
    return vm
  }

  // MARK: Moving to the problem

  func testEveryRefusedSaveIsCounted() async {
    let school = schoolForm()
    school.formState.website = "not a url"
    _ = await school.submitSchool()
    XCTAssertEqual(school.refusedSaves, 1)
    school.formState.website = "still not"
    _ = await school.submitSchool()
    XCTAssertEqual(school.refusedSaves, 2)

    let coach = coachForm()
    coach.formState.instagramHandle = "not a handle!"
    _ = await coach.submitCoach()
    XCTAssertEqual(coach.refusedSaves, 1)
  }

  func testFirstProblemFieldFollowsFormOrder_foldedOrNot() {
    var school = SchoolFormErrors.empty
    XCTAssertNil(school.firstField)
    school.notes = "x"
    XCTAssertEqual(school.firstField, .notes)
    school.website = "x"
    XCTAssertEqual(school.firstField, .website)
    school.state = "x"
    XCTAssertEqual(school.firstField, .state)
    school.city = "x"
    XCTAssertEqual(school.firstField, .city)
    school.name = "x"
    XCTAssertEqual(school.firstField, .name)

    var coach = CoachFormErrors.empty
    XCTAssertNil(coach.firstField)
    coach.instagramHandle = "x"
    XCTAssertEqual(coach.firstField, .instagram)
    coach.phone = "x"
    XCTAssertEqual(coach.firstField, .phone)
    coach.email = "x"
    XCTAssertEqual(coach.firstField, .email)
    coach.lastName = "x"
    XCTAssertEqual(coach.firstField, .lastName)
    coach.firstName = "x"
    XCTAssertEqual(coach.firstField, .firstName)
    coach.role = "x"
    XCTAssertEqual(coach.firstField, .role)
  }

  private struct CoachFormHost: View {
    @Bindable var vm: AddCoachViewModel
    var body: some View {
      Form {
        CoachFormView(
          formState: $vm.formState, formErrors: $vm.formErrors, isDisabled: false,
          onValidateField: vm.validateField, onValidateRole: vm.validateRole, refusedSaves: vm.refusedSaves)
      }
    }
  }

  private func focusedField(in view: UIView) -> UITextField? {
    if let field = view as? UITextField, field.isFirstResponder { return field }
    return view.subviews.lazy.compactMap { self.focusedField(in: $0) }.first
  }

  func testRefusedCoachSave_movesToTheProblem() async throws {
    let vm = coachForm()
    vm.formState.email = "not an email"
    let window = try hostScreen(CoachFormHost(vm: vm))
    defer { window.isHidden = true }
    await settleScreen()
    XCTAssertNil(focusedField(in: window))
    _ = await vm.submitCoach()
    await settleScreen()
    XCTAssertEqual(focusedField(in: window)?.text, "not an email")
  }

  // MARK: Correcting a refused field

  func testCorrectingARefusedWebsite_enablesAddStraightAway() async {
    let vm = schoolForm()
    vm.formState.website = "not a url"
    _ = await vm.submitSchool()
    XCTAssertTrue(vm.isSubmitDisabled)
    vm.formState.website = "not a url either"
    XCTAssertNotNil(vm.formErrors.website, "still wrong, so still said")
    vm.formState.website = "https://example.edu"
    XCTAssertNil(vm.formErrors.website)
    XCTAssertFalse(vm.isSubmitDisabled)
  }

  func testCorrectingARefusedCoachField_enablesAddStraightAway() async {
    let vm = coachForm()
    vm.formState.instagramHandle = "not a handle!"
    _ = await vm.submitCoach()
    XCTAssertTrue(vm.isSubmitDisabled)
    vm.formState.instagramHandle = "coachjo"
    XCTAssertNil(vm.formErrors.instagramHandle)
    XCTAssertFalse(vm.isSubmitDisabled)
  }

  func testTypingNeverAddsAnErrorBeforeASave() {
    let vm = schoolForm()
    vm.formState.website = "n"
    XCTAssertFalse(vm.formErrors.hasErrors)
  }

  // MARK: Late nights and removed end dates

  private func date(_ day: String, _ time: String) -> Date {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd HH:mm"
    return formatter.date(from: "\(day) \(time)")!
  }

  private func eventForm() -> CreateEventViewModel {
    CreateEventViewModel(eventsService: MockEventsService(), userId: "user-1", familyUnitId: "fam-1")
  }

  private func request(_ vm: CreateEventViewModel) -> CreateEventRequest {
    CreateEventRequest.from(formData: vm.formData, userId: "user-1", familyUnitId: "fam-1")
  }

  func testLateNightEvent_endsTheNextDay() {
    let vm = eventForm()
    vm.handleStartDateChanged(date("2026-12-31", "12:00"))
    vm.handleStartTimeChanged(date("2026-12-31", "23:30"))
    let sent = request(vm)
    XCTAssertEqual([sent.startDate, sent.startTime], ["2026-12-31", "23:30"])
    XCTAssertEqual([sent.endDate, sent.endTime], ["2027-01-01", "00:30"])
  }

  func testLateNightEvent_withTheEndDateRemoved_stillNeverEndsBeforeItStarts() {
    let vm = eventForm()
    vm.handleStartDateChanged(date("2026-12-31", "12:00"))
    vm.formData.endDate = nil
    vm.handleStartTimeChanged(date("2026-12-31", "23:30"))
    XCTAssertEqual(request(vm).endDate, "2027-01-01")
  }

  func testSameDayAndLaterEndDates_areSentAsChosen() {
    let vm = eventForm()
    vm.handleStartDateChanged(date("2026-05-01", "12:00"))
    vm.handleStartTimeChanged(date("2026-05-01", "09:00"))
    XCTAssertEqual(request(vm).endDate, "2026-05-01")
    vm.formData.endTime = vm.formData.startTime
    XCTAssertEqual(request(vm).endDate, "2026-05-01", "ending as it starts is not after midnight")
    vm.formData.endDate = date("2026-05-03", "12:00")
    vm.formData.endTime = date("2026-05-01", "08:00")
    XCTAssertEqual(request(vm).endDate, "2026-05-03")
    vm.formData.endDate = nil
    vm.formData.endTime = nil
    XCTAssertNil(request(vm).endDate)
  }

  func testRemovedEndDate_staysRemovedWhenTheStartMoves() {
    let vm = eventForm()
    vm.handleStartDateChanged(date("2026-05-01", "12:00"))
    vm.formData.endDate = nil
    vm.handleStartDateChanged(date("2026-05-08", "12:00"))
    XCTAssertNil(vm.formData.endDate)
  }

  func testEndDateRemovedThenAddedAgain_followsAsBefore() {
    let vm = eventForm()
    vm.handleStartDateChanged(date("2026-05-01", "12:00"))
    vm.formData.endDate = nil
    vm.formData.endDate = date("2026-05-02", "12:00")
    vm.handleStartDateChanged(date("2026-05-08", "12:00"))
    XCTAssertEqual(vm.formData.endDate, date("2026-05-02", "12:00"), "a chosen end is left alone")
    vm.choose(EventDateChoice(start: date("2026-06-01", "12:00"), end: nil, context: ""))
    vm.handleStartDateChanged(date("2026-06-04", "12:00"))
    XCTAssertEqual(vm.formData.endDate, date("2026-06-04", "12:00"))
  }

  // MARK: Back link contrast

  /// Reads the pixels of the role screen's header strip, where only the Back link is drawn on the green.
  func testSignupBackLink_isReadableOnTheGreen() async throws {
    let window = try hostScreen(NavigationStack { SignupView() })
    window.overrideUserInterfaceStyle = .light
    defer { window.isHidden = true }
    await settleScreen()
    let top = window.safeAreaInsets.top
    let strip = CGRect(x: 0, y: top, width: 160, height: 52)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 2
    format.preferredRange = .standard
    let image = UIGraphicsImageRenderer(bounds: strip, format: format).image { _ in
      window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
    }
    let cgImage = try XCTUnwrap(image.cgImage)
    var pixels = [UInt8](repeating: 0, count: cgImage.width * cgImage.height * 4)
    let context = try XCTUnwrap(CGContext(
      data: &pixels, width: cgImage.width, height: cgImage.height, bitsPerComponent: 8,
      bytesPerRow: cgImage.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.draw(cgImage, in: CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height))
    let luminances = stride(from: 0, to: pixels.count, by: 4).map { index -> Double in
      let channels = (0..<3).map { offset -> Double in
        let value = Double(pixels[index + offset]) / 255
        return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
      }
      return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
    }
    let background = try XCTUnwrap(luminances.first)
    let best = luminances.map { (max($0, background) + 0.05) / (min($0, background) + 0.05) }.max() ?? 0
    XCTAssertGreaterThanOrEqual(best, 4.5)
  }
}
