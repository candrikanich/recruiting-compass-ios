import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// Hosts a real list screen in a window and reads what VoiceOver can reach on it (`VoiceOverProbe`).
/// Every service is a mock: nothing here talks to a backend.
@MainActor
class SkeletonScreenTestCase: XCTestCase {
  nonisolated deinit {}

  /// SwiftUI only builds its accessibility tree when an assistive client is on. XCUITest switches automation on
  /// for the app it drives; a hosted unit test has to do it itself (the call AccessibilitySnapshot makes). Test
  /// target only, never shipped. If it stops working the probe sees nothing and every cold-load test fails.
  private static let accessibilityAutomation: Void = {
    guard let library = dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW),
          let setEnabled = dlsym(library, "_AXSSetAutomationEnabled") else { return }
    typealias SetEnabled = @convention(c) (Int32) -> Void
    unsafeBitCast(setEnabled, to: SetEnabled.self)(1)
  }()

  let mockAuth = MockAuthManager()
  private(set) lazy var family = ParentViewingAthleteFixture.makeFamilyManager(authManager: mockAuth)
  private lazy var environmentAuth = AuthManager(
    supabaseManager: MockSupabaseManager(), biometricService: MockBiometricService(),
    accountProvisioning: MockAccountProvisioning(), persistSession: { _ in }
  )
  private let entitlements = EntitlementStore(service: MockEntitlementService())

  override func setUp() {
    super.setUp()
    Self.accessibilityAutomation
  }

  func makeGate() -> AsyncGate { AsyncGate(timeout: .seconds(30)) }

  func host(_ screen: some View, dark: Bool = false) -> UIWindow {
    // In the host app's scene, so the window is really on screen (drawn, laid out per frame) like a user's.
    let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    let window = scene.map(UIWindow.init(windowScene:)) ?? UIWindow()
    window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
    window.overrideUserInterfaceStyle = dark ? .dark : .light
    window.rootViewController = UIHostingController(
      rootView: screen.environment(environmentAuth).environment(family).environment(entitlements)
    )
    window.makeKeyAndVisible()
    return window
  }

  /// A test window gets no display-driven layout, so a `List` that replaces other content would keep a zero
  /// frame and no rows. Force the pass a frame would run.
  func traverse(_ window: UIWindow) -> [String] {
    window.rootViewController?.view.setNeedsLayout()
    window.layoutIfNeeded()
    return VoiceOverProbe.focusableLabels(in: window)
  }

  /// Polls the probe until `done` holds or ~3 s pass; returns the last traversal.
  func reachable(in window: UIWindow, until done: @escaping ([String]) -> Bool) async -> [String] {
    var labels: [String] = []
    for _ in 0..<60 {
      labels = traverse(window)
      if done(labels) { break }
      try? await Task.sleep(for: .milliseconds(50))
    }
    return labels
  }

  /// Cold load: `gate` holds the screen's first fetch, so the screen sits in its loading state. VoiceOver must
  /// reach exactly one `label` element, no placeholder text, and no other loading indicator.
  /// `start` kicks the load off for a screen that does not load itself on appear.
  func assertColdLoadShowsSkeleton(
    _ screen: some View, label: String, gate: AsyncGate, start: (() async -> Void)? = nil,
    file: StaticString = #filePath, line: UInt = #line
  ) async {
    let window = host(screen)
    defer { gate.open(); window.isHidden = true }
    let load = start.map { start in Task { await start() } }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered, "\(label): the screen never started loading", file: file, line: line)

    let labels = await reachable(in: window) { $0.contains(label) }
    XCTAssertEqual(labels.filter { $0 == label }.count, 1,
                   "\(label): VoiceOver should reach one skeleton element; got \(labels)", file: file, line: line)
    XCTAssertFalse(labels.contains { $0.localizedCaseInsensitiveContains("placeholder") },
                   "\(label): placeholder text is reachable; got \(labels)", file: file, line: line)
    XCTAssertFalse(labels.contains { $0.hasPrefix("Loading") && $0 != label },
                   "\(label): another loading indicator is reachable; got \(labels)", file: file, line: line)
    // Two screens labelled their old spinner "Loading <thing>" too, so VoiceOver alone can't tell it apart.
    XCTAssertEqual(spinnerCount(in: window), 0, "\(label): a spinner is on screen while loading",
                   file: file, line: line)
    gate.open()
    await load?.value
  }

  /// SwiftUI draws a circular `ProgressView` with a `UIActivityIndicatorView`.
  private func spinnerCount(in view: UIView) -> Int {
    (view is UIActivityIndicatorView ? 1 : 0) + view.subviews.reduce(0) { $0 + spinnerCount(in: $1) }
  }

  /// Empty or failed load: once the held fetch is released and the load ends, the skeleton must be gone, so the
  /// screen's empty or error state can show. Catches a condition that keys the skeleton on emptiness alone.
  /// `onEntered` runs while the load is held (e.g. to make the rest of it fail).
  func assertSettlesWithoutSkeleton(
    _ screen: some View, label: String, failed: Bool, gate: AsyncGate, isLoading: @escaping () -> Bool,
    start: (() async -> Void)? = nil, onEntered: () -> Void = {},
    file: StaticString = #filePath, line: UInt = #line
  ) async {
    let name = "\(label) [\(failed ? "failed" : "empty") load]"
    let window = host(screen)
    defer { gate.open(); window.isHidden = true }
    let load = start.map { start in Task { await start() } }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered, "\(name): the screen never started loading", file: file, line: line)
    onEntered()
    gate.open()
    await load?.value
    for _ in 0..<60 where isLoading() {
      try? await Task.sleep(for: .milliseconds(50))
    }
    XCTAssertFalse(isLoading(), "\(name): the load never finished", file: file, line: line)

    try? await Task.sleep(for: .milliseconds(300))
    let labels = traverse(window)
    XCTAssertFalse(labels.contains(label), "\(name): skeleton still shown after the load ended; got \(labels)",
                   file: file, line: line)
    XCTAssertFalse(labels.isEmpty, "\(name): nothing rendered after the load ended", file: file, line: line)
  }

  /// Refresh: the screen loads `row` with the gate open, then `arm` shuts the gate and `refresh` reloads.
  /// While the reload is in flight the row must stay and the skeleton must not appear.
  /// `isLoading` (nil where the view model never flags a refresh as loading) proves the reload is in flight.
  func assertRefreshKeepsRows(
    _ screen: some View, label: String, row: String, gate: AsyncGate, isLoading: (() -> Bool)?,
    load: (() async -> Void)? = nil, arm: () -> Void, refresh: @escaping () async -> Void,
    file: StaticString = #filePath, line: UInt = #line
  ) async {
    let window = host(screen)
    defer { gate.open(); window.isHidden = true }
    await load?()
    let before = await reachable(in: window) { labels in labels.contains { $0.contains(row) } }
    XCTAssertTrue(before.contains { $0.contains(row) }, "\(label): rows never rendered; got \(before)",
                  file: file, line: line)

    arm()
    let reload = Task { await refresh() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered, "\(label): the refresh never started", file: file, line: line)
    if let isLoading {
      XCTAssertTrue(isLoading(), "\(label): the refresh is not flagged as loading", file: file, line: line)
    }

    try? await Task.sleep(for: .milliseconds(400))
    let during = traverse(window)
    XCTAssertFalse(during.contains(label), "\(label): skeleton replaced the rows on refresh; got \(during)",
                   file: file, line: line)
    XCTAssertTrue(during.contains { $0.contains(row) }, "\(label): rows gone during refresh; got \(during)",
                  file: file, line: line)
    gate.open()
    await reload.value
  }
}

/// A cache that never hits and, once `gate` is set, holds every lookup. The list view models read the cache
/// after raising `isLoading`, so this holds them in their loading state on a cold load and on a refresh alike.
final class MissingCache: CacheManaging, @unchecked Sendable {
  var gate: AsyncGate?

  init(gate: AsyncGate? = nil) { self.gate = gate }

  func get<T: Decodable & Sendable>(_ type: T.Type, forKey key: String) async -> T? {
    await gate?.wait()
    return nil
  }

  func set<T: Encodable & Sendable>(_ value: T, forKey key: String, ttlSeconds: TimeInterval) async {}
  func remove(forKey key: String) async {}
  func removeAll() async {}
}

/// Realtime channels that never connect.
struct NoRealtime: TasksRealtimeManaging, DocumentsRealtimeManaging {
  func subscribe(athleteId: String, onChange: @escaping @MainActor @Sendable () -> Void) async throws {}
  func subscribe(familyUnitId: String, onChange: @escaping @MainActor @Sendable () -> Void) async throws {}
  func unsubscribe() async {}
}
