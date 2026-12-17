import XCTest
@testable import TheRecruitingCompass

/// Structure checks for what the runtime tests cannot see: Release-only branches, the Reduce Motion body, and the
/// Debug gallery's gating. Behaviour is covered by `SkeletonScreensTests` (each real screen, cold load, refresh,
/// empty and failed load) and `SkeletonLoadingUITests`. Every scan reads the file through `SwiftSourceLexer`, so text
/// in a comment or a string literal can neither satisfy nor hide a match, and bans `#if` (bar a screen's trailing
/// Debug test seam) so a compiled-out branch cannot either. The a11y chain and the Reduce Motion body are compared
/// whole: a change to either has to be a deliberate edit of the expected text below, reviewed against the Must-never.
final class SkeletonSourceGuardTests: XCTestCase {
  // MARK: - Source access

  private static let appSourceRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("TheRecruitingCompass")

  private static func lexed(_ relativePath: String) throws -> SwiftSourceLexer.Lexed {
    SwiftSourceLexer.lex(try String(
      contentsOf: appSourceRoot.appendingPathComponent(relativePath), encoding: .utf8))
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

  private func assertNoConditionalCompilation(_ lexed: SwiftSourceLexer.Lexed, _ file: String) {
    assertNoConditionalCompilation(in: lexed.code, file)
  }

  private func assertNoConditionalCompilation(in code: String, _ file: String) {
    for directive in ["#if", "#elseif", "#else"] {
      XCTAssertFalse(code.contains(directive), "\(file) must not use \(directive): it can compile code out")
    }
  }

  /// A screen may end with one Debug-only extension, its test seam (`SkeletonScreensTests`), and no other
  /// conditional: the behaviour tests run Debug builds, so an `#else` branch could ship a different loading UI.
  /// The seam may only build the screen the normal way and swap in the injected view model (and, on Tasks and
  /// Documents, the realtime channel). Anything more, such as switching a flag on, would be behaviour Release
  /// never gets and the Debug-only runtime tests could not see.
  private func assertOnlyTrailingTestSeam(_ lexed: SwiftSourceLexer.Lexed, _ file: String) throws {
    let code = lexed.normalized
    guard let seam = code.range(of: "#if DEBUG extension ", options: .backwards) else {
      return assertNoConditionalCompilation(in: code, file)
    }
    let seamShape = try Regex(
      #"#if DEBUG extension \w+ \{ init\(viewModel: \w+(, realtime: any \w+)?\) \{ "#
        + #"self\.init\((athleteUserId: "⟦\d+⟧", familyUnitId: nil, isReadOnly: viewModel\.isReadOnly)?\) "#
        + #"_viewModel = State\(initialValue: viewModel\)( makeRealtimeService = \{ realtime \})? \} \} #endif"#
    )
    let tail = String(code[seam.lowerBound...])
    XCTAssertNotNil(try seamShape.wholeMatch(in: tail),
                    "\(file): the trailing Debug seam may only swap in the injected view model; got \(tail)")
    assertNoConditionalCompilation(in: String(code[..<seam.lowerBound]), file)
  }

  // MARK: - VoiceOver: one "Loading <thing>" element, rows not exposed

  func test_skeletonView_isOneLabelledElement_withItsPlaceholderRowsIgnored() throws {
    let path = "Shared/Components/SkeletonListView.swift"
    let skeleton = try Self.lexed(path)
    assertNoConditionalCompilation(skeleton, path)
    let code = skeleton.normalized
    XCTAssertTrue(code.contains(".redacted(reason: .placeholder)"))
    XCTAssertFalse(code.contains("ProgressView"))
    XCTAssertTrue(code.contains(
      ".shimmer() .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top) "
        + ".accessibilityElement(children: .ignore) .accessibilityLabel(label) "
        + ".accessibilityAddTraits(.updatesFrequently)"
    ), "container chain changed: the skeleton must be one labelled element with its placeholder rows ignored")
    XCTAssertEqual(code.components(separatedBy: ".accessibilityElement(").count - 1, 1)
    XCTAssertFalse(code.contains(".accessibilityHidden("), "hidden views are still listed to automation; use .ignore")
    XCTAssertTrue(code.contains(".fill(SkeletonListView.avatarFill)"))
  }

  // MARK: - Reduce Motion

  func test_shimmerBody_hasOneDecision_andNothingBypassesIt() throws {
    let path = "Shared/Components/ShimmerModifier.swift"
    let shimmer = try Self.lexed(path)
    assertNoConditionalCompilation(shimmer, path)
    let code = shimmer.normalized
    XCTAssertTrue(code.contains("@Environment(\\.accessibilityReduceMotion) private var reduceMotion"))
    XCTAssertTrue(code.contains("extension View { func shimmer() -> some View { modifier(ShimmerModifier()) } }"))
    let body = try XCTUnwrap(Self.block(starting: "func body(content: Content)", in: code))
    XCTAssertTrue(body.hasPrefix("func body(content: Content) -> some View { if Self.sweeps(reduceMotion: reduceMotion) {"),
                  "the sweep must be gated by sweeps(reduceMotion:)")
    XCTAssertTrue(body.hasSuffix("} else { content.opacity(Self.restingOpacity) } }"),
                  "under Reduce Motion the placeholder stays static at the resting opacity")
    XCTAssertEqual(body.components(separatedBy: "TimelineView").count - 1, 1, "one animation source, inside the gate")
  }

  // MARK: - Screens

  static let migratedScreens: [(file: String, label: String)] = [
    ("Coaches/Views/CoachesListView", "Loading coaches"),
    ("Schools/Presentation/Views/SchoolsListView", "Loading schools"),
    ("Interactions/Views/InteractionsListView", "Loading interactions"),
    ("Events/Views/EventsListView", "Loading events"),
    ("Deadlines/Views/DeadlinesListView", "Loading deadlines"),
    ("Tasks/Views/TasksListView", "Loading tasks"),
    ("Offers/Views/OffersListView", "Loading offers"),
    ("Documents/Views/DocumentsListView", "Loading documents"),
    ("Notifications/Views/NotificationsListView", "Loading notifications"),
    ("InboundDrafts/Views/InboundDraftsView", "Loading drafts"),
    ("Suggestions/Views/SuggestionsListView", "Loading action items"),
    ("ActivityFeed/Views/ActivityFeedView", "Loading activity"),
    ("VideoLinks/Views/VideoLinksEditorView", "Loading video links"),
    ("CommunicationTemplates/Views/CommunicationTemplatesView", "Loading templates")
  ]

  /// Names whose effect differs between Debug (where the screen tests run) and Release, or between the test host
  /// and the shipped app: build-configuration checks, assertions, launch arguments and environment, the app's own
  /// launch flags, class lookups and the main bundle. Simple word boundaries, so `Swift.assert` and `` `assert` ``
  /// count; the default Unicode rules read `Swift.assert` as one word.
  private static let buildDependentNames = [
    /\b(?:_is(?:Debug|Release|Fast)AssertConfiguration|assert(?:ionFailure)?|precondition(?:Failure)?|debugPrint)\b/
      .wordBoundaryKind(.simple),
    /\b(?:ProcessInfo|AppEntryPoint|LaunchEnvironment|NSClassFromString)\b|\bBundle\s*\.\s*main\b/
      .wordBoundaryKind(.simple)
  ]

  /// The first build- or host-dependent name in lexed screen code, if any.
  static func buildDependentUse(in code: String) -> String? {
    buildDependentNames.lazy.compactMap { code.firstMatch(of: $0).map { String($0.output) } }.first
  }

  func test_buildDependentUse_catchesQualifiedAndEscapedCalls_notLookalikes() {
    for call in ["Swift.assert(x)", "Swift.precondition(x)", "Swift.debugPrint(x)", "`assert`(x)", "assert(x)",
                 "a && Swift._isDebugAssertConfiguration()", "ProcessInfo.processInfo.arguments",
                 "AppEntryPoint.launchedAsUnitTestHost", "NSClassFromString(c)", "Bundle.main.bundleURL",
                 "LaunchEnvironment.isUnitTestHost(environment: e)"] {
      XCTAssertNotNil(Self.buildDependentUse(in: call), "should catch \(call)")
    }
    for lookalike in ["assertSomething(x)", "myassert(x)", "preconditions", "debugPrinter", "Bundle.mainView"] {
      XCTAssertNil(Self.buildDependentUse(in: lookalike), "should not catch \(lookalike)")
    }
  }

  func test_everyListScreen_usesSkeletonWithItsOwnLabel_andNoFullScreenSpinner() throws {
    XCTAssertEqual(Self.migratedScreens.count, 14)
    let call = try Regex(#"SkeletonListView\(label: String\(localized: "⟦(\d+)⟧"\)"#)
    for screen in Self.migratedScreens {
      let path = "Features/\(screen.file).swift"
      let source = try Self.lexed(path)
      try assertOnlyTrailingTestSeam(source, screen.file)
      let labels = source.code.matches(of: call).compactMap { $0.output[1].substring }
        .compactMap { source.literal(at: String($0)) }
      XCTAssertEqual(labels, [screen.label],
                     "\(screen.file) must show SkeletonListView labelled \"\(screen.label)\" once")
      for spinner in ["LoadingStateView(", "ProgressView("] {
        XCTAssertFalse(source.code.contains(spinner), "\(screen.file) still has a full-screen spinner (\(spinner))")
      }
      XCTAssertNil(
        source.code.firstMatch(of: /\b(if|guard|while)\s+!?(true|false)\b/),
        "\(screen.file) gates its loading UI on a constant"
      )
      // Debug- or host-only behaviour without `#if`. None of the 14 screens uses any of these on main.
      let buildDependent = Self.buildDependentUse(in: source.code)
      XCTAssertTrue(buildDependent == nil,
                    "\(screen.file) uses \(buildDependent ?? ""), which behaves differently in Release")
    }
  }

  // MARK: - The debug gallery cannot reach Release

  func test_skeletonGallery_isCompiledOutOfRelease_atEveryLayer() throws {
    for file in ["SkeletonGalleryApp", "VoiceOverProbe"] {
      let debugOnly = try Self.lexed("Shared/Debug/\(file).swift").normalized
      XCTAssertTrue(debugOnly.hasPrefix("#if DEBUG ") && debugOnly.hasSuffix(" #endif"),
                    "\(file) must be Debug-only")
      XCTAssertEqual(debugOnly.components(separatedBy: "#if").count - 1, 1, "\(file): one #if wrapping everything")
    }

    let launch = try Self.lexed("Core/Utilities/LaunchEnvironment.swift").normalized
    let reader = try XCTUnwrap(Self.block(
      starting: "static func skeletonGalleryLabel(arguments: [String]) -> String? {", in: launch))
    XCTAssertTrue(reader.contains("{ #if DEBUG guard let flag") && reader.hasSuffix("#else nil #endif }"),
                  "Release must return nil without looking at the arguments")

    let entry = try Self.lexed("AppEntryPoint.swift").normalized
    XCTAssertTrue(entry.contains(
      "#if DEBUG if LaunchEnvironment.skeletonGalleryLabel(arguments: ProcessInfo.processInfo.arguments) != nil "
        + "{ SkeletonGalleryApp.main() return } #endif"
    ), "the entry-point branch into the gallery must sit inside #if DEBUG")
  }

  func test_skeletonGalleryLabel_readsTheValueAfterTheFlag() {
    XCTAssertEqual(LaunchEnvironment.skeletonGalleryLabel(arguments: ["app", "--skeleton-gallery", "Loading coaches"]),
                   "Loading coaches")
    XCTAssertNil(LaunchEnvironment.skeletonGalleryLabel(arguments: ["app", "--uitesting"]))
    XCTAssertNil(LaunchEnvironment.skeletonGalleryLabel(arguments: ["app", "--skeleton-gallery"]))
  }
}
