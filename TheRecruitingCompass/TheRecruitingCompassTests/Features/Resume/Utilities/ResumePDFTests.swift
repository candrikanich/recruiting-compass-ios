import PDFKit
import XCTest
@testable import TheRecruitingCompass

@MainActor
final class ResumePDFTests: XCTestCase {
  nonisolated deinit {}

  private func document(_ input: Resume.Input, chosen: Set<Resume.ContactKey> = []) throws -> PDFDocument {
    let data = try XCTUnwrap(ResumePDF.render(Resume(input, chosen: chosen)))
    return try XCTUnwrap(PDFDocument(data: data))
  }

  private func fullInput(textLength: Int) -> Resume.Input {
    let long = String(String(repeating: "Regional showcase ", count: 20).prefix(textLength))
    return .init(
      name: "Sam Rivera", gradYear: 2028, sport: "Baseball", positions: ["Shortstop"], school: "Mesa Ridge High School",
      metrics: ["exit_velo", "sixty_time", "pop_time", "velocity"].map {
        .init(metricType: $0, value: 80, recordedDate: "2026-11-05", source: "Coach")
      },
      gpa: 3.6, satScore: 1180, actScore: 27, intendedMajor: "Kinesiology",
      films: [.init(url: "https://hudl.example/v/1", title: "Highlights", health: .healthy)],
      awards: (1...8).map { ProfileAward(title: "\(long) \($0)", year: 2026) },
      activities: ProfileActivity.Kind.allCases.flatMap { kind in
        (1...8).map { ProfileActivity(kind: kind, title: "\(long) \($0)", detail: "\(long) end\($0)") }
      },
      contact: [.email: "sam@example.com", .phone: "4805550142", .hometown: "Mesa, AZ"])
  }

  func test_shortResume_isOneLetterPage_withReadableText() throws {
    let pdf = try document(.init(name: "Lee Nguyễn", gradYear: 2027, sport: "Swimming", actScore: 27))
    XCTAssertEqual(pdf.pageCount, 1)
    XCTAssertEqual(pdf.page(at: 0)?.bounds(for: .mediaBox).size, ResumePage.size)
    let text = try XCTUnwrap(pdf.string)
    XCTAssertTrue(text.contains("Class of 2027"), text)
    XCTAssertTrue(text.contains("ACT: 27"), text)
  }

  func test_overfullResume_staysOnOnePage_withNothingCutOff() throws {
    let input = fullInput(textLength: 118)
    let pdf = try document(input)
    XCTAssertEqual(pdf.pageCount, 1)
    // The last line on the page, so nothing above it can be missing either.
    let last = try XCTUnwrap(pdf.findString("end8", withOptions: []).last)
    let page = try XCTUnwrap(pdf.page(at: 0))
    XCTAssertTrue(page.bounds(for: .mediaBox).contains(last.bounds(for: page)))
  }

  func test_moreText_getsSmallerPrint() {
    let short = ResumePDF.layout(Resume(.init(name: "Sam"), chosen: []))
    let long = ResumePDF.layout(Resume(fullInput(textLength: 30), chosen: []))
    XCTAssertEqual(short.textSize, ResumePDF.textSizes.first)
    XCTAssertLessThan(long.textSize, short.textSize)
  }

  func test_contactDetails_printOnlyWhenPicked() throws {
    XCTAssertFalse(try XCTUnwrap(document(fullInput(textLength: 10)).string).contains("sam@example.com"))
    let picked = try XCTUnwrap(document(fullInput(textLength: 10), chosen: [.email]).string)
    XCTAssertTrue(picked.contains("sam@example.com"))
    XCTAssertFalse(picked.contains("555-0142"))
  }

  func test_videoAddress_canBeTapped() throws {
    let page = try XCTUnwrap(document(fullInput(textLength: 10)).page(at: 0))
    XCTAssertEqual(page.annotations.compactMap(\.url).map(\.absoluteString), ["https://hudl.example/v/1"])
  }
}
