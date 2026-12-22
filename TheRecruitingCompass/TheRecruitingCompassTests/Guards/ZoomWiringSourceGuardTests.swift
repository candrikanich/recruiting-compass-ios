import XCTest
@testable import TheRecruitingCompass

/// The row-to-detail zoom is pure wiring (a source on each row, a matching transition on each destination), and no
/// behavioural test can see it: UI tests run with animations off. So this pins every line of it. Lexed, so text in a
/// comment or string cannot satisfy a match. Deleting any one of these lines, or pointing a destination at a
/// different id than its row, fails here.
final class ZoomWiringSourceGuardTests: XCTestCase {
  private static let appSourceRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("TheRecruitingCompass")

  private static func code(_ relativePath: String) throws -> String {
    SwiftSourceLexer.lex(try String(
      contentsOf: appSourceRoot.appendingPathComponent(relativePath), encoding: .utf8)).code
  }

  private static func count(_ pattern: String, in code: String) -> Int {
    code.ranges(of: try! Regex(pattern)).count
  }

  private static func sourcePattern(_ id: String) -> String {
    let id = NSRegularExpression.escapedPattern(for: id)
    return #"\.matchedTransitionSource\(\s*id:\s*"# + id + #",\s*in:\s*rowZoomNamespace\s*\)"#
  }

  private static func zoomPattern(_ id: String) -> String {
    let id = NSRegularExpression.escapedPattern(for: id)
    return #"\.navigationTransition\(\s*\.zoom\(\s*sourceID:\s*"# + id + #",\s*in:\s*rowZoomNamespace\s*\)\s*\)"#
  }

  private func assertZoom(
    _ file: String, sources: [String], destinations: [String], file callerFile: StaticString = #filePath,
    line: UInt = #line
  ) throws {
    let code = try Self.code(file)
    XCTAssertTrue(code.contains("@Namespace private var rowZoomNamespace"), "\(file) lost its zoom namespace",
                  file: callerFile, line: line)
    let allSources = Self.count(#"\.matchedTransitionSource\(\s*id:"#, in: code)
    let allZooms = Self.count(#"\.navigationTransition\(\s*\.zoom\("#, in: code)
    XCTAssertEqual(allSources, sources.count, "\(file) has \(allSources) transition sources", file: callerFile, line: line)
    XCTAssertEqual(allZooms, destinations.count, "\(file) has \(allZooms) zoom destinations", file: callerFile, line: line)
    // Exact per id: a grid card and a list row both use `doc.id`, so one `doc.title` among them must not hide behind
    // the other.
    for (id, expected) in Dictionary(grouping: sources, by: { $0 }).mapValues(\.count) {
      XCTAssertEqual(
        Self.count(Self.sourcePattern(id), in: code), expected,
        "\(file): expected \(expected) row source(s) for \(id)", file: callerFile, line: line)
    }
    for id in destinations {
      XCTAssertEqual(
        Self.count(Self.zoomPattern(id), in: code), 1, "\(file): zoom destination for \(id) missing", file: callerFile, line: line)
    }
  }

  func test_eventsRowZoomsIntoItsDetail() throws {
    try assertZoom("Features/Events/Views/EventsListView.swift", sources: ["event.id"], destinations: ["eventId"])
    let code = try Self.code("Features/Events/Views/EventsListView.swift")
    XCTAssertEqual(Self.count(#"NavigationLink\(\s*value:\s*EventDestination\.detail\(event\.id\)\s*\)"#, in: code), 1,
                  "the row must push through the list-owned destination so the namespace reaches the detail")
    XCTAssertEqual(Self.count(#"case\s+\.detail\(let eventId\):"#, in: code), 1,
                   "the zoom destination must use the pushed event id as-is, not a value derived from it")
    XCTAssertTrue(code.contains(".navigationDestination(for: EventDestination.self)"),
                  "the list must register the destination it pushes")
  }

  func test_offersRowZoomsIntoItsDetail() throws {
    try assertZoom("Features/Offers/Views/OffersListView.swift", sources: ["offer.id"], destinations: ["offerId"])
  }

  func test_documentsRowsAndCardsZoomIntoTheViewer() throws {
    try assertZoom("Features/Documents/Views/DocumentsListView.swift",
                   sources: ["doc.id", "doc.id"], destinations: ["document.id"])
  }
}
