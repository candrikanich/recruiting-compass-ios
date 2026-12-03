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
    _ status: TimelineStatPills.Status?, typeSize: DynamicTypeSize = .large
  ) throws -> Render {
    let view = TimelineStatPills(
      status: status, taskCompleted: 1, taskTotal: 2, milestonesCompleted: 1, milestonesTotal: 4
    )
    .frame(width: width)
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
  private func lastInkRow(_ render: Render, column: Int) -> Int? {
    let columnWidth = Int((width - 2 * spacing) / 3 * scale)
    let left = column * Int((width - 2 * spacing) / 3 * scale + spacing * scale)
    let fill = render.rgba(left + columnWidth / 2, 2)
    for y in stride(from: render.height - 1, through: 0, by: -1) {
      for x in (left + 24)..<(left + columnWidth - 24) {
        let pixel = render.rgba(x, y)
        let differs = (0..<3).contains { abs(pixel[$0] - fill[$0]) > 24 }
        if pixel[3] > 200 && differs { return y }
      }
    }
    return nil
  }

  /// ios#728: "Milestones" broke mid-word at xxxLarge, so that card's content ran a line taller than Tasks'
  /// and its progress bar landed below its neighbour's. Neither card has a caption, so the bars must line up.
  func testProgressBars_lineUpAcrossCards_atXLargeAndXXXLarge() throws {
    for typeSize in [DynamicTypeSize.xLarge, .xxLarge, .xxxLarge] {
      let render = try render(status(.onTrack), typeSize: typeSize)
      XCTAssertEqual(
        try XCTUnwrap(lastInkRow(render, column: 2)), try XCTUnwrap(lastInkRow(render, column: 1)),
        "\(typeSize): the Milestones bar should sit at the Tasks bar's row")
    }
  }
}
