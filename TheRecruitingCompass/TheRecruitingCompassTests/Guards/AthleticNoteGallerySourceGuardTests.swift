import XCTest
@testable import TheRecruitingCompass

/// The Debug-only athletic-note gallery (`--athletic-note-gallery`) cannot reach Release, checked at every layer the
/// way `SkeletonSourceGuardTests` checks the skeleton gallery. Every scan reads through `SwiftSourceLexer`, so a
/// comment or string literal can neither satisfy nor hide a match.
final class AthleticNoteGallerySourceGuardTests: XCTestCase {
  private static let appSourceRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("TheRecruitingCompass")

  private static func normalized(_ relativePath: String) throws -> String {
    SwiftSourceLexer.lex(try String(
      contentsOf: appSourceRoot.appendingPathComponent(relativePath), encoding: .utf8)).normalized
  }

  /// The brace-balanced block that starts at `header` in already-lexed code.
  private static func block(starting header: String, in code: String) -> String? {
    guard let start = code.range(of: header) else { return nil }
    var depth = 0
    var end = start.upperBound
    for index in code[start.lowerBound...].indices {
      if code[index] == "{" { depth += 1 }
      if code[index] == "}" {
        depth -= 1
        if depth == 0 { end = code.index(after: index); break }
      }
    }
    return String(code[start.lowerBound..<end])
  }

  func test_gallerySource_isOneDebugOnlyFile() throws {
    let gallery = try Self.normalized("Shared/Debug/AthleticHiddenNoteGalleryApp.swift")
    XCTAssertTrue(gallery.hasPrefix("#if DEBUG ") && gallery.hasSuffix(" #endif"),
                  "AthleticHiddenNoteGalleryApp must be Debug-only")
    XCTAssertEqual(gallery.components(separatedBy: "#if").count - 1, 1,
                   "AthleticHiddenNoteGalleryApp: one #if wrapping everything")
    XCTAssertTrue(gallery.contains("struct AthleticHiddenNoteGalleryApp: App"))

    let note = try Self.normalized("Features/PublicProfile/Views/AthleticHiddenNote.swift")
    XCTAssertFalse(note.contains("#if"), "the shipped note must not carry Debug-only code")
    XCTAssertFalse(note.contains("AthleticHiddenNoteGallery"), "the gallery lives only in Shared/Debug")
  }

  func test_launchFlag_isFalseInRelease_withoutReadingTheArguments() throws {
    let launch = try Self.normalized("Core/Utilities/LaunchEnvironment.swift")
    let reader = try XCTUnwrap(Self.block(
      starting: "static func showsAthleticNoteGallery(arguments: [String]) -> Bool {", in: launch))
    XCTAssertTrue(reader.contains("{ #if DEBUG arguments.contains(") && reader.hasSuffix("#else false #endif }"),
                  "Release must return false without looking at the arguments; got \(reader)")
  }

  func test_entryPointBranch_sitsInItsOwnDebugBlock() throws {
    let entry = try Self.normalized("AppEntryPoint.swift")
    XCTAssertTrue(entry.contains(
      "#endif #if DEBUG if LaunchEnvironment.showsAthleticNoteGallery(arguments: ProcessInfo.processInfo.arguments) "
        + "{ AthleticHiddenNoteGalleryApp.main() return } #endif"
    ), "the entry-point branch into the athletic-note gallery must sit in its own #if DEBUG after the skeleton block")
    XCTAssertEqual(entry.components(separatedBy: "AthleticHiddenNoteGalleryApp").count - 1, 1,
                   "only the guarded branch may reach the gallery")
  }

  func test_launchFlag_readsOnlyItsOwnArgument() {
    XCTAssertTrue(LaunchEnvironment.showsAthleticNoteGallery(arguments: ["app", "--athletic-note-gallery"]))
    XCTAssertFalse(LaunchEnvironment.showsAthleticNoteGallery(arguments: ["app", "--skeleton-gallery", "x"]))
  }
}
