import SwiftUI
import XCTest
@testable import TheRecruitingCompass

private struct EmptyMarker: View { var body: some View { Color.clear } }
private struct FailureMarker: View { var body: some View { Color.clear } }
private struct ContentMarker: View { var body: some View { Color.clear } }

@MainActor
final class SkeletonListTests: XCTestCase {
  nonisolated deinit {}

  // MARK: - Helpers

  /// Follows `_ConditionalContent` branches down to the concrete view a `@ViewBuilder` switch picked.
  private func resolvedLeaf(of view: Any) -> Any {
    var current = view
    while String(describing: type(of: current)).hasPrefix("_ConditionalContent"),
          let storage = Mirror(reflecting: current).children.first?.value,
          let branch = Mirror(reflecting: storage).children.first?.value {
      current = branch
    }
    return current
  }

  private func loadableLeaf(
    phase: LoadablePhase,
    skeleton: SkeletonListView? = nil
  ) -> Any {
    let sut = LoadableContent(
      phase: phase,
      skeleton: skeleton,
      empty: { EmptyMarker() },
      failure: { FailureMarker() },
      content: { ContentMarker() }
    )
    return resolvedLeaf(of: sut.body)
  }

  // MARK: - SkeletonListView accessibility contract

  func test_shimmer_stopsUnderReduceMotion() {
    XCTAssertFalse(ShimmerModifier.pulses(reduceMotion: true))
    XCTAssertTrue(ShimmerModifier.pulses(reduceMotion: false))
  }

  func test_skeleton_sourceHidesPlaceholdersAndAnnouncesLoadingOnce() throws {
    let source = try Self.source("Shared/Components/SkeletonListView.swift")
    XCTAssertTrue(source.contains(".redacted(reason: .placeholder)"))
    XCTAssertEqual(source.components(separatedBy: ".accessibilityHidden(true)").count - 1, 1,
                   "the placeholder rows are hidden from VoiceOver exactly once, at the container")
    XCTAssertEqual(source.components(separatedBy: ".accessibilityLabel(label)").count - 1, 1,
                   "one 'Loading <thing>' element")
    XCTAssertTrue(source.contains(".accessibilityAddTraits(.updatesFrequently)"))
    XCTAssertTrue(source.contains(".shimmer()"), "shimmer comes from ShimmerModifier, which honours Reduce Motion")
    XCTAssertFalse(source.contains("ProgressView"))
  }

  // MARK: - LoadableContent phases

  func test_loadableContent_loadingWithSkeleton_showsSkeleton() {
    let leaf = loadableLeaf(phase: .loading, skeleton: SkeletonListView(label: "Loading coaches"))
    let skeleton = leaf as? SkeletonListView
    XCTAssertNotNil(skeleton, "expected SkeletonListView, got \(type(of: leaf))")
    XCTAssertEqual(skeleton?.label, "Loading coaches")
  }

  func test_loadableContent_loadingWithoutSkeleton_keepsSpinner() {
    XCTAssertTrue(loadableLeaf(phase: .loading) is LoadingStateView)
  }

  func test_loadableContent_failed_neverShowsSkeleton() {
    let leaf = loadableLeaf(phase: .failed("boom"), skeleton: SkeletonListView(label: "Loading x"))
    XCTAssertTrue(leaf is FailureMarker, "got \(type(of: leaf))")
  }

  func test_loadableContent_empty_neverShowsSkeleton() {
    let leaf = loadableLeaf(phase: .empty, skeleton: SkeletonListView(label: "Loading x"))
    XCTAssertTrue(leaf is EmptyMarker, "got \(type(of: leaf))")
  }

  func test_loadableContent_populated_neverShowsSkeleton() {
    let leaf = loadableLeaf(phase: .populated, skeleton: SkeletonListView(label: "Loading x"))
    XCTAssertTrue(leaf is ContentMarker, "got \(type(of: leaf))")
  }

  // MARK: - Screens

  private static let featuresRoot = "Features/"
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

  func test_everyListScreen_usesSkeletonWithItsOwnLabel_andNoFullScreenSpinner() throws {
    XCTAssertEqual(Self.migratedScreens.count, 14)
    for screen in Self.migratedScreens {
      let source = try Self.source("\(Self.featuresRoot)\(screen.file).swift")
      XCTAssertTrue(
        source.contains("SkeletonListView(label: String(localized: \"\(screen.label)\")"),
        "\(screen.file) must show SkeletonListView labelled \"\(screen.label)\""
      )
      XCTAssertFalse(source.contains("LoadingStateView("), "\(screen.file) still uses the full-screen spinner")
    }
  }

  // MARK: - Source access

  private static let appSourceRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().appendingPathComponent("TheRecruitingCompass")

  private static func source(_ relativePath: String) throws -> String {
    try String(contentsOf: appSourceRoot.appendingPathComponent(relativePath), encoding: .utf8)
  }
}
