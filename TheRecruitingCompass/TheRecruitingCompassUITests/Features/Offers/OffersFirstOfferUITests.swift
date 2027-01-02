import XCTest

/// An athlete with no offers can log one (ios#1119), driven through the Debug-only `--offers-gallery`: the real offers
/// screen over made-up data, so no backend or sign-in is needed.
final class OffersFirstOfferUITests: XCTestCase {
  private var app: XCUIApplication!
  private var screen: OffersListScreenObject!

  private var firstOfferButton: XCUIElement { app.buttons["Log your first offer"] }
  private var formTitle: XCUIElement { app.staticTexts["Log new offer"] }
  private var schoolPicker: XCUIElement {
    app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'school, required' OR label == 'Select school'")).firstMatch
  }
  private var percentageField: XCUIElement { app.textFields["Scholarship percentage, enter 0 to 100"] }

  override func setUp() {
    continueAfterFailure = false
  }

  @MainActor
  private func launch(_ extraArguments: String...) {
    app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launchArguments.append("--offers-gallery")
    app.launchArguments.append(contentsOf: extraArguments)
    app.launch()
    screen = OffersListScreenObject(app: app)
    XCTAssertTrue(screen.addOfferButton.waitForExistence(timeout: 15))
  }

  @MainActor
  private func capture(_ name: String) {
    let shot = XCTAttachment(screenshot: app.screenshot())
    shot.name = name
    shot.lifetime = .keepAlways
    add(shot)
  }

  @MainActor
  private func chooseSchool() {
    schoolPicker.tap()
    let school = app.buttons["State University"]
    XCTAssertTrue(school.waitForExistence(timeout: 5))
    school.tap()
  }

  @MainActor
  private func typePercentage(_ text: String) {
    percentageField.tap()
    percentageField.typeText(text)
  }

  @MainActor
  private func tapSave() {
    let save = screen.saveOfferButton
    if !save.isHittable { app.scrollViews.firstMatch.swipeUp() }
    save.tap()
  }

  @MainActor
  private func assertFormAloneAndCancel() {
    XCTAssertTrue(formTitle.waitForExistence(timeout: 5), "the form opens")
    XCTAssertFalse(screen.emptyStateTitle.exists, "the form replaces the empty state")
    XCTAssertFalse(screen.allSummaryCards.firstMatch.exists, "no counts before anything is logged")
    XCTAssertFalse(app.staticTexts["No matching offers"].exists, "nothing was filtered out")
    let cancel = screen.cancelAddOfferButton
    if !cancel.isHittable { app.scrollViews.firstMatch.swipeUp() }
    cancel.tap()
    XCTAssertTrue(screen.emptyStateTitle.waitForExistence(timeout: 5))
    XCTAssertFalse(formTitle.exists)
  }

  @MainActor
  func testNoOffers_logYourFirstOfferOpensTheForm_andCancelGoesBack() {
    launch()
    XCTAssertTrue(firstOfferButton.waitForExistence(timeout: 5))
    firstOfferButton.tap()
    capture("first-offer-form")
    assertFormAloneAndCancel()
  }

  @MainActor
  func testNoOffers_plusOpensTheSameForm_andCancelGoesBack() {
    launch()
    XCTAssertTrue(screen.emptyStateTitle.waitForExistence(timeout: 5))
    screen.tapAddOffer()
    assertFormAloneAndCancel()
  }

  @MainActor
  func testSavingTheFirstOffer_showsItInTheList() {
    launch()
    XCTAssertTrue(firstOfferButton.waitForExistence(timeout: 5))
    firstOfferButton.tap()
    XCTAssertTrue(formTitle.waitForExistence(timeout: 5))
    chooseSchool()
    typePercentage("50")
    tapSave()

    XCTAssertTrue(screen.pendingCard.waitForExistence(timeout: 5), "the counts appear with the first offer")
    XCTAssertTrue(screen.pendingCard.label.hasPrefix("1 "))
    XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'State University'")).firstMatch.exists)
    XCTAssertFalse(formTitle.exists, "a saved form closes")
    XCTAssertFalse(screen.emptyStateTitle.exists)
    capture("first-offer-saved")
  }

  /// The save fails, then Retry reloads the list while the form is open, and the reload brings in the first offer.
  @MainActor
  func testFailedSaveAndReload_keepTheFormAndWhatWasTyped() {
    launch("--offers-gallery-save-fails")
    XCTAssertTrue(firstOfferButton.waitForExistence(timeout: 5))
    firstOfferButton.tap()
    XCTAssertTrue(formTitle.waitForExistence(timeout: 5))
    chooseSchool()
    typePercentage("40")
    tapSave()

    let error = app.alerts["Error"]
    XCTAssertTrue(error.waitForExistence(timeout: 5))
    XCTAssertTrue(error.staticTexts["Failed to save offer. Please try again."].exists)
    error.buttons["Retry"].tap()

    XCTAssertTrue(percentageField.waitForExistence(timeout: 3), "the form stays up while the list reloads")
    XCTAssertFalse(screen.allSummaryCards.firstMatch.exists, "the reload is still running")
    XCTAssertEqual(percentageField.value as? String, "40")

    XCTAssertTrue(screen.pendingCard.waitForExistence(timeout: 25), "the offer logged elsewhere arrives")
    XCTAssertTrue(formTitle.exists, "and the form is still open")
    XCTAssertEqual(percentageField.value as? String, "40")
    XCTAssertTrue(schoolPicker.exists)
    capture("failed-save-kept")
  }

  @MainActor
  func testWithAnOfferLogged_plusStillAddsAnother() {
    launch("--offers-gallery-logged")
    XCTAssertTrue(screen.pendingCard.waitForExistence(timeout: 5))
    screen.tapAddOffer()
    XCTAssertTrue(formTitle.waitForExistence(timeout: 5))
    XCTAssertTrue(screen.pendingCard.exists, "the counts stay above the form")
    chooseSchool()
    tapSave()

    XCTAssertTrue(formTitle.waitForNonExistence(timeout: 5))
    XCTAssertTrue(screen.pendingCard.label.hasPrefix("2 "))
  }

  @MainActor
  func testReadOnlyFamily_neitherButtonOpensTheForm() {
    launch("--offers-gallery-read-only")
    XCTAssertTrue(app.buttons["read-only-banner-see-plan"].waitForExistence(timeout: 5), "the plan has loaded")

    for open in [firstOfferButton, screen.addOfferButton] {
      XCTAssertTrue(open.waitForExistence(timeout: 5))
      open.tap()
      let notice = app.alerts["Read-only plan"]
      XCTAssertTrue(notice.waitForExistence(timeout: 5))
      notice.buttons["Close"].tap()
      XCTAssertTrue(notice.waitForNonExistence(timeout: 5))
      XCTAssertFalse(formTitle.exists)
      XCTAssertTrue(screen.emptyStateTitle.exists)
    }
  }
}
