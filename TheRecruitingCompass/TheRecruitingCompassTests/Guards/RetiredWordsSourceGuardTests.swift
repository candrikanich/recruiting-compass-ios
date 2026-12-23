import XCTest

/// Words the app stopped using, so one idea keeps one name on every screen. The web app has the same check.
/// Only string literals count, so type names and comments may keep the old words.
final class RetiredWordsSourceGuardTests: XCTestCase {
  private static let appSourceRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("TheRecruitingCompass")

  /// "player" as a word people read. A bare "player" is the saved role, and paths and URLs keep it too.
  /// "Field Player" is a water polo position; "player development" is how coaches describe their approach.
  private static let playerWord = #"(?<![\w./:-])(?<!Field )players?(?![\w:/-]|\.\w| development| growth)"#
  private static let retiredEverywhere: [(pattern: String, use: String)] = [
    (#"(?s)^(?=.*\s).*"# + playerWord, "athlete"),
    (#"(?-i:^Players?$)"#, "Athlete")
  ]

  private static let retired: [(pattern: String, use: String)] = [
    (#"^Coach emails$|\bcoach emails? to review|\bforwarded coach emails?|\bReview coach email"#, "Forwarded emails"),
    (#"^Coach email forwarding"#, "Forwarded emails"),
    (#"^Player (details|profile)$|→ Player details|and player details$|(load|save) player details"#, "Athlete profile"),
    (#"\bPhases? (&|and) letters"#, "Your plan & letters"),
    (#"\brecruiting phases?\b|\bphases of\b|— phases,"#, "plan, or the school year"),
    (#"^Phase \d"#, "nothing: a build phase means nothing to a family")
  ]

  /// The legal pages keep their own terms, except that they say "athlete" like the rest of the app.
  static func violations(in source: String, isLegal: Bool = false) -> [String] {
    SwiftSourceLexer.lex(source).literals.flatMap { literal in
      (isLegal ? retiredEverywhere : retired + retiredEverywhere)
        .filter { literal.range(of: $0.pattern, options: [.regularExpression, .caseInsensitive]) != nil }
        .map { "\"\(literal)\": use \($0.use)" }
    }
  }

  func test_noScreenUsesARetiredWord() throws {
    let walker = try XCTUnwrap(FileManager.default.enumerator(at: Self.appSourceRoot, includingPropertiesForKeys: nil))
    var scanned = 0
    for case let url as URL in walker where url.pathExtension == "swift" {
      // Lexing every file is slow, and most hold none of these words.
      let source = try String(contentsOf: url, encoding: .utf8)
      scanned += 1
      let mentions = ["coach email", "player details", "player profile", "phase"]
        .contains { source.range(of: $0, options: .caseInsensitive) != nil }
      let isLegal = url.path.contains("/Features/Legal/")
      let saysPlayer = source.range(of: Self.playerWord, options: [.regularExpression, .caseInsensitive]) != nil
      guard saysPlayer || (mentions && !isLegal) else { continue }
      let userFacing = source.split(separator: "\n", omittingEmptySubsequences: false)
        .filter { !$0.localizedCaseInsensitiveContains("logger.") }.joined(separator: "\n")
      XCTAssertEqual(Self.violations(in: userFacing, isLegal: isLegal), [], url.lastPathComponent)
    }
    XCTAssertGreaterThan(scanned, 500, "the app's source was not found")
  }

  func test_guardCatchesOldWords_andAllowsTheNewOnes() {
    for old in ["Coach emails", "Review forwarded coach emails", "Player details", "Phases & Letters", "Phase 5",
                "Player", "Invite your player", "Players can't leave.", "a 13–17 player's account"] {
      XCTAssertEqual(Self.violations(in: "Text(\"\(old)\")").isEmpty, false, old)
    }
    for current in ["Forwarded emails", "Preview a coach email", "Forward coach emails", "Athlete profile", "phases",
                    "player", "Field Player", "Player development first", "api/family/player-details"] {
      XCTAssertEqual(Self.violations(in: "Text(\"\(current)\")"), [], current)
    }
  }
}
