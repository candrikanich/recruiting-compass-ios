import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// "Open task" on Home and in the widget used to stop at the top of Timeline, leaving the person to find the task.
@MainActor
final class TimelineLinkedTaskTests: XCTestCase {
  nonisolated deinit {}

  private final class Link {
    var taskId: String?
    init(_ taskId: String?) { self.taskId = taskId }
  }

  private let tasks = MockTasksService()
  private let api = MockTimelineAPIService()
  private var window: UIWindow?

  override func setUp() async throws {
    tasks.stubbedTasksByGrade = [
      9: (0..<30).map { task("nine-\($0)", grade: 9) }, 10: [],
      11: (0..<30).map { task("eleven-\($0)", grade: 11) }, 12: []
    ]
  }

  override func tearDown() async throws {
    window?.isHidden = true
    window = nil
  }

  func test_linkedTask_inAnotherYear_isOnScreenWithItsDetailsOpen() async throws {
    AccessibilityAutomation.require()
    let link = Link("eleven-20")
    let host = try await show(link)

    let row = try XCTUnwrap(row("eleven-20", in: host.view), "the task's year didn't open")
    XCTAssertTrue(
      host.view.bounds.contains(CGPoint(x: row.accessibilityFrame.midX, y: row.accessibilityFrame.minY + 1)),
      "the task is off screen at \(row.accessibilityFrame)")
    XCTAssertTrue(detailsAreOpen(row))
    XCTAssertNil(link.taskId, "it would open again on the next reload")
  }

  func test_failedLoad_keepsTheLink_andTheRetryOpensIt() async throws {
    AccessibilityAutomation.require()
    tasks.shouldThrowFetchError = true
    let viewModel = makeViewModel()
    let link = Link("eleven-20")
    let host = try await show(link, viewModel: viewModel)
    XCTAssertEqual(link.taskId, "eleven-20")

    tasks.shouldThrowFetchError = false
    await viewModel.load()
    try await Task.sleep(for: .seconds(1.5))
    XCTAssertNil(link.taskId)
    XCTAssertTrue(detailsAreOpen(try XCTUnwrap(row("eleven-20", in: host.view))))
  }

  /// Tasks load but phase and status don't, so the error covers tasks that are already there.
  func test_partlyFailedLoad_keepsTheLink_andTheRetryOpensIt() async throws {
    AccessibilityAutomation.require()
    api.shouldThrowError = true
    let viewModel = makeViewModel()
    let link = Link("eleven-20")
    let host = try await show(link, viewModel: viewModel)
    XCTAssertFalse(viewModel.allTasks.isEmpty)
    XCTAssertNotNil(viewModel.errorMessage)
    XCTAssertEqual(link.taskId, "eleven-20")

    api.shouldThrowError = false
    await viewModel.load()
    try await Task.sleep(for: .seconds(1.5))
    XCTAssertNil(link.taskId)
    XCTAssertTrue(detailsAreOpen(try XCTUnwrap(row("eleven-20", in: host.view))))
  }

  func test_taskThatNoLongerExists_leavesTimelineAsItWas() async throws {
    let viewModel = makeViewModel()
    let link = Link("removed")
    _ = try await show(link, viewModel: viewModel)
    XCTAssertNil(link.taskId)
    XCTAssertEqual(viewModel.expandedPhaseGrade, 9)
  }

  // MARK: - Helpers

  private func task(_ id: String, grade: Int) -> TaskWithStatus {
    TaskWithStatus(
      id: id, title: "Task \(id).", gradeLevel: grade, category: "academic", required: true,
      whyItMatters: "Because \(id)", athleteTask: nil, hasIncompletePrerequisites: false)
  }

  private func makeViewModel() -> TimelineViewModel {
    let auth = MockAuthManager()
    auth.setMockUser(User(
      id: "solo-user-1", email: "teen@example.com", emailConfirmedAt: nil,
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .player))
    return TimelineViewModel(
      tasksService: tasks, apiService: api, preferenceService: MockPreferenceManager(),
      authManager: auth, familyManager: FamilyManager(familyService: MockFamilyService(), authManager: auth),
      dashboardService: MockDashboardService())
  }

  private func show(_ link: Link, viewModel: TimelineViewModel? = nil) async throws -> UIViewController {
    let host = UIHostingController(rootView: NavigationStack {
      RecruitingTimelineView(viewModel: viewModel ?? makeViewModel())
    }
      .environment(\.linkedTimelineTask, Binding(get: { link.taskId }, set: { link.taskId = $0 }))
      .environment(FamilyManager.shared)
      .environment(NuxProgressManager.shared))
    let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    window.rootViewController = host
    window.makeKeyAndVisible()
    self.window = window
    try await Task.sleep(for: .seconds(2))
    return host
  }

  private func detailsAreOpen(_ row: NSObject) -> Bool {
    (row.accessibilityCustomActions ?? []).contains { $0.name == TimelineTaskAccessibility.Action.hideDetails.name }
  }

  private func row(_ id: String, in node: NSObject) -> NSObject? {
    if node.accessibilityLabel?.contains("Task \(id).") == true { return node }
    let count = node.accessibilityElementCount()
    var children: [NSObject] = []
    if count != NSNotFound, count > 0 {
      children = (0..<count).compactMap { node.accessibilityElement(at: $0) as? NSObject }
    }
    children += (node as? UIView)?.subviews ?? []
    for child in children {
      if let match = row(id, in: child) { return match }
    }
    return nil
  }
}
