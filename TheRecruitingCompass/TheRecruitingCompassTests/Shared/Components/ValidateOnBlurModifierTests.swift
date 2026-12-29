import SwiftUI
import XCTest
@testable import TheRecruitingCompass

@MainActor
final class ValidateOnBlurModifierTests: XCTestCase {
  func testLeavingAFilledFieldValidates() {
    XCTAssertTrue(ValidateOnBlurModifier.shouldValidate(text: "abc", hasError: false))
  }

  func testPassingThroughAnEmptyFieldIsQuiet() {
    XCTAssertFalse(ValidateOnBlurModifier.shouldValidate(text: "", hasError: false))
  }

  func testAnEmptiedFieldThatShowsAnErrorIsRechecked() {
    XCTAssertTrue(ValidateOnBlurModifier.shouldValidate(text: "", hasError: true))
  }
}
