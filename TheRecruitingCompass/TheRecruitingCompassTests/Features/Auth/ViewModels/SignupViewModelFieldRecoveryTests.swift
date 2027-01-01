import XCTest
@testable import TheRecruitingCompass

/// ios#600: a fixed field stops showing its error without Return, and leaving the form forgets a blocked submit.
@MainActor
final class SignupViewModelFieldRecoveryTests: XCTestCase {
  nonisolated deinit {}

  private var sut: SignupViewModel!

  override func setUp() {
    super.setUp()
    sut = SignupViewModel(
      authManager: MockAuthManager(), guardianService: MockGuardianService(),
      turnstileTokenProvider: MockTurnstileTokenProvider())
  }

  override func tearDown() {
    sut = nil
    super.tearDown()
  }

  func testFixingTheConfirmationClearsTheMismatchWhileTyping() {
    sut.password = "StrongPass123"
    sut.confirmPassword = "StrongPass124"
    sut.validateConfirmPassword()
    XCTAssertNotNil(sut.fieldErrors[.confirmPassword])

    sut.confirmPassword = sut.password

    XCTAssertNil(sut.fieldErrors[.confirmPassword])
  }

  func testFixingTheGuardianEmailClearsItsErrorWhileTyping() {
    sut.selectRole(.player)
    sut.dateOfBirth = Calendar.current.date(byAdding: .year, value: -15, to: .now)
    sut.guardianEmail = "parent"
    sut.validateGuardianEmail()
    XCTAssertNotNil(sut.fieldErrors[.guardianEmail])

    sut.guardianEmail = "parent@example.com"

    XCTAssertNil(sut.fieldErrors[.guardianEmail])
  }

  func testFixingTheZipCodeClearsItsErrorWhileTyping() {
    sut.zipCode = "1234"
    sut.validateZipCode()
    XCTAssertNotNil(sut.fieldErrors[.zipCode])

    sut.zipCode = "12345"

    XCTAssertNil(sut.fieldErrors[.zipCode])
  }

  func testGoingBackToRoleSelectionClearsTheBlockedSubmit() async {
    sut.selectRole(.parent)
    await sut.signup()
    XCTAssertTrue(sut.submitWasBlocked)

    sut.backToRoleSelection()
    sut.selectRole(.parent)

    XCTAssertFalse(sut.submitWasBlocked)
  }
}
