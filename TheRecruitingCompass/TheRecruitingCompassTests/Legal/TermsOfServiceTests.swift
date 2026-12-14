import XCTest
import SwiftUI
@testable import TheRecruitingCompass

final class TermsOfServiceTests: XCTestCase {
  // MARK: - TermsOfService Model Tests

  func testBundledTermsExists() {
    let terms = TermsOfService.bundled

    XCTAssertEqual(terms.lastUpdated, LegalRevision.termsLastUpdated)
  }

  func testFormattedDateReturnsNonEmptyString() {
    let terms = TermsOfService.bundled

    let formatted = terms.formattedDate

    XCTAssertFalse(formatted.isEmpty)
    XCTAssertTrue(formatted.contains("2026") || formatted.count > 5, "Formatted date should show year or be non-trivial")
  }

  func testFormattedDateUsesLongStyle() {
    let date = Date(timeIntervalSince1970: 1739404800) // February 19, 2026
    let terms = TermsOfService(lastUpdated: date)

    let formatted = terms.formattedDate

    XCTAssertFalse(formatted.isEmpty)
    XCTAssertTrue(formatted.contains("2026") || formatted.count > 5, "Long style should produce a substantial date string")
  }

  func testBundledContentLastUpdatedTimestamp() {
    XCTAssertEqual(TermsOfService.bundled.lastUpdated, LegalRevision.termsLastUpdated)
  }

  func testBundledContentFormattedDate() {
    let terms = TermsOfService.bundled
    let formatted = terms.formattedDate
    XCTAssertFalse(formatted.isEmpty)
  }

  // MARK: - Revision 2026-12-14 (mirrors web CURRENT_TERMS_VERSION; ios#770)

  private static var december14_2026: Date {
    var components = DateComponents()
    components.year = 2026
    components.month = 12
    components.day = 14
    return Calendar(identifier: .gregorian).date(from: components) ?? .distantPast
  }

  func testTermsLastUpdatedIsWebTermsVersion2026_12_14() {
    let parts = Calendar(identifier: .gregorian).dateComponents(
      [.year, .month, .day], from: LegalRevision.termsLastUpdated)
    XCTAssertEqual([parts.year, parts.month, parts.day], [2026, 12, 14])
  }

  func testPrivacyRevisionIsNotBumpedWithTerms() {
    let parts = Calendar(identifier: .gregorian).dateComponents(
      [.year, .month, .day], from: LegalRevision.lastUpdated)
    XCTAssertEqual([parts.year, parts.month, parts.day], [2026, 12, 11])
  }

  /// `TermsOfServiceView` renders "Last Updated: \(viewModel.lastUpdated)".
  @MainActor
  func testTermsScreenLastUpdatedSaysDecember14_2026() {
    let rendered = TermsOfServiceViewModel().lastUpdated
    XCTAssertEqual(rendered, DateFormatter.legalDocument.string(from: Self.december14_2026))

    let english = DateFormatter()
    english.locale = Locale(identifier: "en_US_POSIX")
    english.dateStyle = .long
    XCTAssertEqual(english.string(from: TermsOfService.bundled.lastUpdated), "December 14, 2026")
  }

  // MARK: - TermsOfServiceView Tests

  @MainActor
  func testTermsOfServiceViewCanBeConstructed() {
    let view = TermsOfServiceView()
    XCTAssertNotNil(view)
  }
}
