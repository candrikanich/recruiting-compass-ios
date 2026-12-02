import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// Hosts a real list screen in a window and reads what VoiceOver can reach on it (`VoiceOverProbe`).
/// Every service is a mock: nothing here talks to a backend.
@MainActor
class SkeletonScreenTestCase: XCTestCase {
  nonisolated deinit {}

  /// SwiftUI only builds its accessibility tree while an assistive client is on. XCUITest switches automation on
  /// for the app it drives; a hosted unit test does it itself (the calls AccessibilitySnapshot makes). The setting
  /// persists on the simulator, so it is switched off and checked off, then on and checked on: a broken call fails
  /// every test here even on a simulator an earlier run left with automation on. Test target only, never shipped.
  private static let automationProblem: String? = {
    guard let library = dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW),
          let setter = dlsym(library, "_AXSSetAutomationEnabled"),
          let getter = dlsym(library, "_AXSAutomationEnabled") else {
      return "libAccessibility's automation calls were not found"
    }
    typealias Setter = @convention(c) (Int32) -> Void
    typealias Getter = @convention(c) () -> Int32
    let setEnabled = unsafeBitCast(setter, to: Setter.self)
    let isEnabled = unsafeBitCast(getter, to: Getter.self)
    setEnabled(0)
    guard isEnabled() == 0 else { return "accessibility automation did not switch off" }
    setEnabled(1)
    guard isEnabled() != 0 else { return "accessibility automation did not switch on" }
    return nil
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
    if let problem = Self.automationProblem { XCTFail(problem) }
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
  /// reach exactly one `label` element, no placeholder text, and no other loading indicator; no spinner is on
  /// screen; and at least 3 placeholder rows are drawn where that element is.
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
    // The element alone could be a bare `Text`, zero rows, or a clipped sliver: require rows actually drawn.
    let skeleton = VoiceOverProbe.focusableElements(in: window).first { $0.accessibilityLabel == label }
    let frame = skeleton.map { window.convert($0.accessibilityFrame, from: window.screen.coordinateSpace) } ?? .zero
    XCTAssertGreaterThanOrEqual(drawnPlaceholderRows(in: window, within: frame), 3,
                                "\(label): fewer than 3 placeholder rows drawn in \(frame)", file: file, line: line)
    gate.open()
    await load?.value
  }

  /// Placeholder rows drawn inside `frame`: vertical runs of at least 24 pt (each avatar is 40 pt) where something in
  /// the leading 90 pt differs from the screen background at the window's right edge. Shimmer only dims the fill,
  /// and even the dimmest pulse stays above the 6-level threshold. A text line is too short to count as a row.
  private func drawnPlaceholderRows(in window: UIWindow, within frame: CGRect) -> Int {
    let area = frame.intersection(window.bounds)
    guard !area.isNull, area.height >= 24 else { return 0 }
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
      window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
    }
    guard let cgImage = image.cgImage else { return 0 }
    let width = cgImage.width
    let height = cgImage.height
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
      guard let context = CGContext(
        data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
      ) else { return false }
      context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
      return true
    }
    guard drawn else { return 0 }
    func differs(_ x: Int, _ other: Int, _ y: Int) -> Bool {
      let first = (y * width + x) * 4
      let second = (y * width + other) * 4
      return (0..<3).contains { abs(Int(pixels[first + $0]) - Int(pixels[second + $0])) >= 6 }
    }
    let columns = stride(from: Int(area.minX), to: min(Int(area.minX) + 90, width - 4), by: 2)
    let backgroundX = width - 3
    var rows = 0
    var run = 0
    for y in Int(area.minY)..<min(Int(area.maxY), height) {
      if columns.contains(where: { differs($0, backgroundX, y) }) {
        run += 1
      } else {
        if run >= 24 { rows += 1 }
        run = 0
      }
    }
    return run >= 24 ? rows + 1 : rows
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
