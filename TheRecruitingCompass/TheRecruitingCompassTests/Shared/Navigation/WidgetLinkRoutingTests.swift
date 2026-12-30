import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// Hosts the real root view with a widget's link already waiting, as on a cold start, and reads where it ends up.
@MainActor
final class WidgetLinkRoutingTests: XCTestCase {
  nonisolated deinit {}

  private final class Spy {
    var link: NextUpDestination?
    var place: RootPlace
    init(link: NextUpDestination?, place: RootPlace) {
      self.link = link
      self.place = place
    }
  }

  private struct Landing {
    let link: NextUpDestination
    let tab: RootTab
    /// Titles of the screens on top of the tab's own.
    let pushed: [String]
  }

  private var window: UIWindow?

  override func tearDown() async throws {
    window?.rootViewController?.dismiss(animated: false)
    window?.isHidden = true
    window = nil
  }

  /// Waits for `hasLanded` instead of a fixed time, which a busy machine outlasts (#990). Then waits a little more, so
  /// a second screen or sheet opening on top is still caught.
  private func open(
    _ link: NextUpDestination, from start: RootPlace, until hasLanded: (Spy, UIViewController) -> Bool
  ) async throws -> (Spy, UIViewController) {
    let spy = Spy(link: link, place: start)
    let root = AdaptiveRootContent(
      pendingPushDestination: .constant(nil),
      pendingNextUp: Binding(get: { spy.link }, set: { spy.link = $0 }),
      place: Binding(get: { spy.place }, set: { spy.place = $0 }))
      .environment(\.horizontalSizeClass, .compact)
      .environment(AuthManager.shared)
      .environment(FamilyManager.shared)
      .environment(NuxProgressManager.shared)
      .environment(EntitlementStore(service: MockEntitlementService()))
    let host = UIHostingController(rootView: root)
    let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    window.rootViewController = host
    window.makeKeyAndVisible()
    self.window = window
    let started = ContinuousClock.now
    while !hasLanded(spy, host), ContinuousClock.now - started < .seconds(30) {
      try await Task.sleep(for: .milliseconds(50))
    }
    try await Task.sleep(for: .milliseconds(500))
    return (spy, host)
  }

  private func pushedScreens(in controller: UIViewController) -> [String] {
    let pushed = (controller as? UINavigationController)?.viewControllers.dropFirst() ?? []
    return pushed.map { $0.navigationItem.title ?? "untitled" } + controller.children.flatMap { pushedScreens(in: $0) }
  }

  func test_aWaitingLink_opensItsScreen_whateverWasOpenBefore() async throws {
    let schools = RootPlace(selection: .destination(.schools))
    let expected = [
      Landing(link: .coaches, tab: .destination(.coaches), pushed: []),
      Landing(link: .timeline, tab: .more, pushed: ["Timeline"]),
      Landing(link: .task(id: "t1"), tab: .more, pushed: ["Timeline"]),
      Landing(link: .settings, tab: .more, pushed: ["Settings"]),
      Landing(link: .events, tab: .destination(.dashboard), pushed: ["Calendar"])
    ]
    for start in [RootPlace(), schools] {
      for landing in expected {
        let link = landing.link
        let (spy, host) = try await open(link, from: start) { spy, host in
          spy.link == nil && spy.place.selection == landing.tab && pushedScreens(in: host) == landing.pushed
        }
        XCTAssertEqual(spy.place.selection, landing.tab, "\(link)")
        XCTAssertNil(spy.link, "\(link) would open again")
        XCTAssertEqual(pushedScreens(in: host), landing.pushed, "\(link)")
      }
    }
  }

  func test_aWaitingLink_opensItsSheetOnHome() async throws {
    for link in [NextUpDestination.addSchool, .addCoach(schoolId: "s1"), .logInteraction, .videoLinks, .metrics] {
      let (spy, host) = try await open(link, from: RootPlace()) { _, host in host.presentedViewController != nil }
      XCTAssertEqual(spy.place, RootPlace(), "\(link)")
      XCTAssertNotNil(host.presentedViewController, "\(link) opened no sheet")
      host.dismiss(animated: false)
    }
  }
}
