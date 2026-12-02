import XCTest

final class SwiftSourceLexerTests: XCTestCase {
  private func code(_ source: String) -> String { SwiftSourceLexer.lex(source).normalized }

  func test_dropsLineAndBlockComments_butKeepsCodeAndUrls() {
    let result = code("""
      let a = 1 // .accessibilityHidden(true)
      /* SkeletonListView(
         /* nested ProgressView() */ still comment */
      let url = URL(string: "https://x.test")
      """)
    XCTAssertEqual(result, "let a = 1 let url = URL(string: \"⟦0⟧\")")
  }

  func test_stringLiteralContentNeverReachesCode_plainRawAndMultiline() {
    let lexed = SwiftSourceLexer.lex(#"""
      let a = ".accessibilityHidden(true)"
      let b = #"SkeletonListView(label: "x") // not a comment"#
      let c = ##"a "# still inside"##
      let d = """
        ProgressView()
        "quoted" #if false
        """
      let e = "escaped \" quote and \\ backslash"
      """#)
    XCTAssertEqual(lexed.literals.count, 5)
    XCTAssertFalse(lexed.code.contains("accessibilityHidden"))
    XCTAssertFalse(lexed.code.contains("SkeletonListView"))
    XCTAssertFalse(lexed.code.contains("ProgressView"))
    XCTAssertFalse(lexed.code.contains("#if"))
    XCTAssertEqual(lexed.literals[0], ".accessibilityHidden(true)")
    XCTAssertEqual(lexed.literals[2], "a \"# still inside")
  }

  func test_interpolationIsPartOfTheLiteral_andNestedStringsDoNotEndIt() {
    let lexed = SwiftSourceLexer.lex(#"let a = "x \(String(localized: "inner )")) y"; let b = 2"#)
    XCTAssertEqual(lexed.normalized, "let a = \"⟦1⟧\"; let b = 2")
    XCTAssertEqual(lexed.literals.last, #"x \(String(localized: "⟦0⟧")) y"#)
  }

  func test_conditionalCompilationStaysVisibleInCode() {
    XCTAssertTrue(code("#if false\nSkeletonListView()\n#else\nProgressView()\n#endif").contains("#if false"))
  }
}
