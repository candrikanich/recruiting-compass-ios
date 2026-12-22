import SwiftUI
import UIKit
import XCTest
@testable import TheRecruitingCompass

/// Renders the real `TimelineStatPills`. Every check compares one render against another at the same size, so no
/// absolute pixel value can drift.
@MainActor
final class TimelineStatPillsRenderingTests: XCTestCase {
  private let scale: CGFloat = 2
  private let width: CGFloat = 390
  private let spacing: CGFloat = 12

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
    typeSize: DynamicTypeSize = .large, width: CGFloat? = nil
  ) throws -> Render {
    let view = TimelineStatPills(
      taskCompleted: 1, taskTotal: 2, milestonesCompleted: 1, milestonesTotal: 4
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

  /// Row of the last ink pixel in a column: the progress bar, whose shape does not depend on the card's icon.
  /// The card's anti-aliased bottom edge (the last few rows) is not ink.
  private func lastInkRow(_ render: Render, column: Int, width: CGFloat) -> Int? {
    let columnWidth = Int((width - spacing) / 2 * scale)
    let left = column * Int((width - spacing) / 2 * scale + spacing * scale)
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

  private func rowHeight(typeSize: DynamicTypeSize) throws -> Int {
    try render(typeSize: typeSize, width: roomyWidth).height
  }

  /// Side by side is one row tall; stacked is two cards tall.
  private func assertSideBySide(
    _ typeSize: DynamicTypeSize, width: CGFloat,
    file: StaticString = #filePath, line: UInt = #line
  ) throws {
    let row = try rowHeight(typeSize: typeSize)
    let height = try render(typeSize: typeSize, width: width).height
    XCTAssertLessThan(height * 2, row * 3, "\(typeSize) at \(width)pt should stay one row", file: file, line: line)
  }

  /// ios#728: "Milestones" broke mid-word at xxxLarge, so that card's content ran a line taller than Tasks'
  /// and its progress bar landed below its neighbour's. Titles one Dynamic Type step down keep these widths in one
  /// row, where the bars must line up (a stacked strip would pass the bar check by accident, so it asserts the row).
  func testProgressBars_lineUpAcrossCards_inOneRow_onPhoneWidths() throws {
    let cases: [(DynamicTypeSize, [CGFloat])] = [
      (.xLarge, [343, 358, 390]), (.xxLarge, [343, 358, 390]), (.xxxLarge, [343, 358, 361, 370, 390, 398])
    ]
    for (typeSize, widths) in cases {
      for width in widths {
        try assertSideBySide(typeSize, width: width)
        let render = try render(typeSize: typeSize, width: width)
        XCTAssertEqual(
          try XCTUnwrap(lastInkRow(render, column: 1, width: width)),
          try XCTUnwrap(lastInkRow(render, column: 0, width: width)),
          "\(typeSize) at \(width)pt: the Milestones bar should sit at the Tasks bar's row")
      }
    }
  }

  /// AX1-AX5 have always stacked; a wide window must not pull them into a row.
  func testCards_stackAtAccessibilitySizes_evenWhenThereIsRoom() throws {
    let row = try rowHeight(typeSize: .xxxLarge)
    let stacked = try render(typeSize: .accessibility1, width: roomyWidth)
    XCTAssertGreaterThan(stacked.height * 2, row * 3, "accessibility1 at \(roomyWidth)pt should stack")
  }
}
