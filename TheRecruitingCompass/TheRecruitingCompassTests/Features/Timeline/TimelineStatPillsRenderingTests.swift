import SwiftUI
import UIKit
import XCTest
@testable import TheRecruitingCompass

/// Renders the real `TimelineStatPills`, so a status caption that `statCard` stops drawing goes red.
/// `TimelineStatPillsTests` pins the text handed to the card; this pins what the card paints.
/// Every check compares one render against another at the same size, so no absolute pixel value can drift.
@MainActor
final class TimelineStatPillsRenderingTests: XCTestCase {
  private let scale: CGFloat = 2
  private let width: CGFloat = 390
  private let spacing: CGFloat = 12
  private let labelsWithText: [StatusLabel] = [.gettingStarted, .onTrack, .slightlyBehind, .atRisk]

  private struct Render {
    let image: CGImage
    let pixels: [UInt8]
    var height: Int { image.height }

    func rgba(_ x: Int, _ y: Int) -> [Int] {
      let offset = (y * image.width + x) * 4
      return (0..<4).map { Int(pixels[offset + $0]) }
    }
  }

  private func render(
    _ status: TimelineStatPills.Status?, typeSize: DynamicTypeSize = .large, width: CGFloat? = nil
  ) throws -> Render {
    let view = TimelineStatPills(
      status: status, taskCompleted: 1, taskTotal: 2, milestonesCompleted: 1, milestonesTotal: 4
    )
    .frame(width: width ?? self.width)
    .environment(\.dynamicTypeSize, typeSize)
    .environment(\.colorScheme, .light)
    let renderer = ImageRenderer(content: view)
    renderer.scale = scale
    let image = try XCTUnwrap(renderer.cgImage)
    var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
    let context = try XCTUnwrap(CGContext(
      data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8,
      bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return Render(image: image, pixels: pixels)
  }

  /// Opaque pixels in the status card (the first of three equal columns) that differ from the card's own fill.
  private func inkInStatusCard(_ render: Render) -> Int {
    let columnWidth = Int((width - 2 * spacing) / 3 * scale)
    let fill = render.rgba(columnWidth / 2, 2)
    var ink = 0
    for y in 0..<render.height {
      for x in 0..<columnWidth {
        let pixel = render.rgba(x, y)
        let differs = (0..<3).contains { abs(pixel[$0] - fill[$0]) > 24 }
        if pixel[3] > 200 && differs { ink += 1 }
      }
    }
    return ink
  }

  /// Row of the first ink pixel (the icon or title) inside one of the three equal columns, away from the corners.
  private func firstInkRow(_ render: Render, column: Int) -> Int? {
    let columnWidth = Int((width - 2 * spacing) / 3 * scale)
    let left = column * Int((width - 2 * spacing) / 3 * scale + spacing * scale)
    let fill = render.rgba(left + columnWidth / 2, 2)
    for y in 0..<render.height {
      for x in (left + 24)..<(left + columnWidth - 24) {
        let pixel = render.rgba(x, y)
        let differs = (0..<3).contains { abs(pixel[$0] - fill[$0]) > 24 }
        if pixel[3] > 200 && differs { return y }
      }
    }
    return nil
  }

  private func status(_ label: StatusLabel?) -> TimelineStatPills.Status {
    .init(score: 40, label: label)
  }

  func testStatusCard_withLabelText_isTallerThanWithout_atEveryTypeSize() throws {
    for typeSize in [DynamicTypeSize.large, .accessibility3] {
      let bare = try render(status(.unknown), typeSize: typeSize).height
      for label in labelsWithText {
        let captioned = try render(status(label), typeSize: typeSize).height
        XCTAssertGreaterThan(captioned, bare, "\(label) at \(typeSize) should draw a caption line")
      }
    }
  }

  func testStatusCard_withoutLabelText_addsNoLine() throws {
    let bare = try render(status(.unknown)).height
    XCTAssertEqual(try render(status(nil)).height, bare, "a nil label reserves no caption space")
    XCTAssertEqual(try render(nil).height, bare, "no status hides the card without changing the others")
  }

  func testStatusCard_paintsTheCaptionText_notJustReservesRoomForIt() throws {
    let bare = inkInStatusCard(try render(status(.unknown)))
    for label in labelsWithText {
      let captioned = inkInStatusCard(try render(status(label)))
      XCTAssertGreaterThan(captioned - bare, 150, "\(label) caption should leave visible text pixels")
    }
  }

  func testHeaders_lineUpAcrossCards_whenStatusCardShowsItsLabel() throws {
    for label in labelsWithText {
      let render = try render(status(label))
      let statusRow = try XCTUnwrap(firstInkRow(render, column: 0))
      for column in [1, 2] {
        XCTAssertEqual(
          try XCTUnwrap(firstInkRow(render, column: column)), statusRow,
          "\(label): card \(column) header should sit at the status card's header row")
      }
    }
  }

  /// Row of the last ink pixel in a column: the progress bar, whose shape does not depend on the card's icon.
  /// The card's anti-aliased bottom edge (the last few rows) is not ink.
  private func lastInkRow(_ render: Render, column: Int, width: CGFloat) -> Int? {
    let columnWidth = Int((width - 2 * spacing) / 3 * scale)
    let left = column * Int((width - 2 * spacing) / 3 * scale + spacing * scale)
    let fill = render.rgba(left + columnWidth / 2, 2)
    for y in stride(from: render.height - 6, through: 0, by: -1) {
      for x in (left + 24)..<(left + columnWidth - 24) {
        let pixel = render.rgba(x, y)
        let differs = (0..<3).contains { abs(pixel[$0] - fill[$0]) > 24 }
        if pixel[3] > 200 && differs { return y }
      }
    }
    return nil
  }

  /// A width that fits every card on one row at any non-accessibility size: the height a one-row render has.
  private let roomyWidth: CGFloat = 600

  private func rowHeight(
    _ status: TimelineStatPills.Status?, typeSize: DynamicTypeSize
  ) throws -> Int {
    try render(status, typeSize: typeSize, width: roomyWidth).height
  }

  /// Side by side is one row tall (a wrapped caption adds a line at most); stacked is three cards tall.
  private func assertSideBySide(
    _ status: TimelineStatPills.Status?, _ typeSize: DynamicTypeSize, width: CGFloat,
    file: StaticString = #filePath, line: UInt = #line
  ) throws {
    let row = try rowHeight(status, typeSize: typeSize)
    let height = try render(status, typeSize: typeSize, width: width).height
    XCTAssertLessThan(height * 2, row * 3, "\(typeSize) at \(width)pt should stay one row", file: file, line: line)
  }

  /// ios#728: "Milestones" broke mid-word at xxxLarge, so that card's content ran a line taller than Tasks'
  /// and its progress bar landed below its neighbour's. Titles one Dynamic Type step down keep these widths in one
  /// row, where the bars must line up (a stacked strip would pass the bar check by accident, so it asserts the row).
  func testProgressBars_lineUpAcrossCards_inOneRow_onPhoneWidths() throws {
    let cases: [(DynamicTypeSize, [CGFloat])] = [
      (.xLarge, [343, 358, 390]), (.xxLarge, [343, 358, 390]), (.xxxLarge, [358, 361, 370, 390, 398])
    ]
    for (typeSize, widths) in cases {
      for width in widths {
        try assertSideBySide(status(.slightlyBehind), typeSize, width: width)
        let render = try render(status(.slightlyBehind), typeSize: typeSize, width: width)
        XCTAssertEqual(
          try XCTUnwrap(lastInkRow(render, column: 2, width: width)),
          try XCTUnwrap(lastInkRow(render, column: 1, width: width)),
          "\(typeSize) at \(width)pt: the Milestones bar should sit at the Tasks bar's row")
      }
    }
  }

  /// At 288pt (iPad Slide Over, Display Zoom) and 343pt (iPhone SE, mini) xxxLarge, titles cannot fit three across
  /// even one step down. The strip must stack rather than truncate "Milestones" or split it mid-word.
  func testCards_stack_whenTitlesCannotFitOnOneLine() throws {
    let row = try rowHeight(status(.onTrack), typeSize: .xxxLarge)
    for width in [288, 343] as [CGFloat] {
      let narrow = try render(status(.onTrack), typeSize: .xxxLarge, width: width)
      XCTAssertGreaterThan(narrow.height, row * 2, "\(width)pt: three stacked cards are over twice one row's height")
    }
  }

  /// Stacked cards each hold a one-line title and value: their heights add up to the one-row card height plus the gaps.
  /// A title or value that wrapped or broke mid-word would make a card, and so the total, taller.
  func testStackedCards_keepTitleAndValueOnOneLine() throws {
    let threeRow = try rowHeight(status(.unknown), typeSize: .xxxLarge)
    let threeStacked = try render(status(.unknown), typeSize: .xxxLarge, width: 288).height
    let expected = 3 * threeRow + 2 * Int(spacing * scale)
    XCTAssertEqual(threeStacked, expected, accuracy: 3, "Status, Tasks and Milestones at 288pt")
  }

  /// AX1-AX5 have always stacked; a wide window must not pull them into a row.
  func testCards_stackAtAccessibilitySizes_evenWhenThereIsRoom() throws {
    let row = try rowHeight(status(.onTrack), typeSize: .xxxLarge)
    let stacked = try render(status(.onTrack), typeSize: .accessibility1, width: roomyWidth)
    XCTAssertGreaterThan(stacked.height, row * 2, "accessibility1 at \(roomyWidth)pt should stack")
  }
}
