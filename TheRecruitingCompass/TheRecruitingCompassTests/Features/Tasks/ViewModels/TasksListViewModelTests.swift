import XCTest
@testable import TheRecruitingCompass

@MainActor
final class TasksListViewModelTests: XCTestCase {
  nonisolated deinit {}
  var viewModel: TasksListViewModel!
  var mockService: MockTasksService!
  var mockAuthManager: MockAuthManager!
  var familyManager: FamilyManager!
  var mockCache: InMemoryCache!
  var mockPreferences: MockPreferenceService!

  override func setUp() async throws {
    mockService = MockTasksService()
    mockPreferences = MockPreferenceService()
    mockAuthManager = MockAuthManager()
    // Fresh instance per test — InMemoryCache.shared would leak state across tests.
    mockCache = InMemoryCache()
    mockAuthManager.setMockUser(User(
      id: "athlete-1",
      email: "a@test.com",
      emailConfirmedAt: nil,
      createdAt: "",
      updatedAt: "",
      role: .player
    ))
    familyManager = FamilyManager(
      familyService: MockFamilyService(),
      authManager: mockAuthManager
    )
    viewModel = TasksListViewModel(
      tasksService: mockService,
      authManager: mockAuthManager,
      familyManager: familyManager,
      cache: mockCache,
      preferenceService: mockPreferences
    )
  }

  override func tearDown() {
    viewModel = nil
    mockService = nil
    mockPreferences = nil
    mockAuthManager = nil
    familyManager = nil
    mockCache = nil
  }

  // The athlete's grad year lives in player preferences; a senior must get grade 12
  // tasks, not the "current year + 2" default.
  func testLoadTasks_UsesGraduationYearFromPlayerPreferences() async throws {
    var details = PlayerDetails.default
    details.graduationYear = try XCTUnwrap(GradeLevelHelper.allowedGraduationYears.first)
    mockPreferences.stubbedPlayerDetails = details

    await viewModel.loadTasks()

    XCTAssertEqual(viewModel.currentGradeLevel, 12)
    XCTAssertEqual(mockService.lastFetchGradeLevel, 12)
    XCTAssertEqual(mockPreferences.fetchedUserIds, ["athlete-1"])
  }

  func testLoadTasks_PreferencesFetchFails_StillLoadsTasks() async {
    mockPreferences.errorToThrow = NSError(domain: "test", code: 1)
    mockService.stubbedTasks = [
      TaskWithStatus(id: "t1", title: "Task 1", gradeLevel: 10, category: "c", required: true, hasIncompletePrerequisites: false)
    ]

    await viewModel.loadTasks()

    XCTAssertEqual(viewModel.tasks.count, 1)
    XCTAssertNil(viewModel.errorMessage)
  }

  func testLoadTasks_Success() async {
    viewModel.graduationYear = 2027
    mockService.stubbedTasks = [
      TaskWithStatus(id: "t1", title: "Task 1", gradeLevel: 10, category: "c", required: true, hasIncompletePrerequisites: false),
      TaskWithStatus(id: "t2", title: "Task 2", gradeLevel: 10, category: "c", required: false, athleteTask: AthleteTaskStatus(taskId: "t2", userId: "u", status: .completed, completedAt: nil), hasIncompletePrerequisites: false)
    ]

    await viewModel.loadTasks()

    XCTAssertEqual(viewModel.tasks.count, 2)
    XCTAssertEqual(viewModel.progressCompleted, 1)
    XCTAssertEqual(viewModel.progressTotal, 2)
    XCTAssertEqual(viewModel.progressPercentage, 50)
    XCTAssertNil(viewModel.errorMessage)
    XCTAssertEqual(mockService.fetchTasksCallCount, 1)
    XCTAssertEqual(mockService.lastFetchAthleteId, "athlete-1")
  }

  func testFilteredTasks_StatusFilter() async {
    mockService.stubbedTasks = [
      TaskWithStatus(id: "t1", title: "A", gradeLevel: 10, category: "c", required: true, hasIncompletePrerequisites: false),
      TaskWithStatus(id: "t2", title: "B", gradeLevel: 10, category: "c", required: true, athleteTask: AthleteTaskStatus(taskId: "t2", userId: "u", status: .completed, completedAt: nil), hasIncompletePrerequisites: false)
    ]
    await viewModel.loadTasks()
    viewModel.setStatusFilter(.completed)

    let filtered = viewModel.filteredTasks
    XCTAssertEqual(filtered.count, 1)
    XCTAssertEqual(filtered.first?.id, "t2")
  }

  // MARK: - Cached filteredTasks Staleness Tests
  // filteredTasks is a cached stored property (Phase 3.3), recomputed via
  // didSet on tasks/statusFilter/urgencyFilter — not read live.

  func testFilteredTasks_UpdatesWhenTasksReassigned_WithoutTouchingFilters() async {
    mockService.stubbedTasks = [
      TaskWithStatus(id: "t1", title: "A", gradeLevel: 10, category: "c", required: true, hasIncompletePrerequisites: false)
    ]
    await viewModel.loadTasks()
    viewModel.setStatusFilter(.notStarted)
    XCTAssertEqual(viewModel.filteredTasks.count, 1)

    // Reassign tasks wholesale (e.g. a reload) without touching filters again.
    viewModel.tasks = [
      TaskWithStatus(id: "t2", title: "B", gradeLevel: 10, category: "c", required: true, athleteTask: AthleteTaskStatus(taskId: "t2", userId: "u", status: .completed, completedAt: nil), hasIncompletePrerequisites: false),
      TaskWithStatus(id: "t3", title: "C", gradeLevel: 10, category: "c", required: true, hasIncompletePrerequisites: false)
    ]

    XCTAssertEqual(viewModel.filteredTasks.count, 1)
    XCTAssertEqual(viewModel.filteredTasks.first?.id, "t3")
  }

  // MARK: - List Fetch Caching Tests (Phase 3.6)

  func testLoadTasks_SecondLoad_UsesCacheAndSkipsService() async {
    viewModel.graduationYear = 2027
    mockService.stubbedTasks = [
      TaskWithStatus(id: "t1", title: "Task 1", gradeLevel: 10, category: "c", required: true, hasIncompletePrerequisites: false)
    ]

    await viewModel.loadTasks()
    XCTAssertEqual(mockService.fetchTasksCallCount, 1)

    mockService.stubbedTasks = [
      TaskWithStatus(id: "t2", title: "Task 2", gradeLevel: 10, category: "c", required: true, hasIncompletePrerequisites: false)
    ]
    await viewModel.loadTasks()

    XCTAssertEqual(mockService.fetchTasksCallCount, 1)
    XCTAssertEqual(viewModel.tasks.first?.id, "t1")
  }

  func testMarkComplete_InvalidatesListCache_RefreshRefetches() async {
    viewModel.graduationYear = 2027
    let task = TaskWithStatus(id: "t1", title: "Task 1", gradeLevel: 10, category: "c", required: true, hasIncompletePrerequisites: false)
    mockService.stubbedTasks = [task]
    await viewModel.loadTasks()
    XCTAssertEqual(mockService.fetchTasksCallCount, 1)

    mockService.stubbedTasks = [
      TaskWithStatus(id: "t1", title: "Task 1", gradeLevel: 10, category: "c", required: true, athleteTask: AthleteTaskStatus(taskId: "t1", userId: "athlete-1", status: .completed, completedAt: nil), hasIncompletePrerequisites: false)
    ]
    await viewModel.markComplete(taskId: "t1")

    // markComplete() already calls refresh() internally — assert it hit the
    // service again (cache miss) rather than serving the pre-completion cache.
    XCTAssertEqual(mockService.fetchTasksCallCount, 2)
  }

  func testTimelineViewModel_MarkComplete_InvalidatesTasksListCache() async {
    viewModel.graduationYear = 2027
    mockService.stubbedTasks = [
      TaskWithStatus(id: "t1", title: "Task 1", gradeLevel: 10, category: "c", required: true, hasIncompletePrerequisites: false)
    ]
    await viewModel.loadTasks()
    XCTAssertEqual(mockService.fetchTasksCallCount, 1)

    // Simulate what TimelineViewModel.markComplete() does on completion from
    // the Timeline screen: invalidate the same cache key via the shared
    // ListCacheKeys builder.
    await mockCache.remove(forKey: ListCacheKeys.tasks(athleteId: "athlete-1", gradeLevel: viewModel.currentGradeLevel))

    mockService.stubbedTasks = [
      TaskWithStatus(id: "t1", title: "Task 1", gradeLevel: 10, category: "c", required: true, hasIncompletePrerequisites: false),
      TaskWithStatus(id: "t2", title: "Task 2", gradeLevel: 10, category: "c", required: true, hasIncompletePrerequisites: false)
    ]
    await viewModel.loadTasks()

    XCTAssertEqual(mockService.fetchTasksCallCount, 2)
    XCTAssertEqual(viewModel.tasks.count, 2)
  }

  func testMarkComplete_LockedTask_DoesNotCallService() async {
    mockService.stubbedTasks = [
      TaskWithStatus(id: "t1", title: "Locked", gradeLevel: 10, category: "c", required: true, hasIncompletePrerequisites: true)
    ]
    await viewModel.loadTasks()

    await viewModel.markComplete(taskId: "t1")

    XCTAssertEqual(mockService.updateTaskStatusCallCount, 0)
  }

  func testMarkComplete_UnlockedTask_CallsService() async {
    mockService.stubbedTasks = [
      TaskWithStatus(id: "t1", title: "Unlocked", gradeLevel: 10, category: "c", required: true, hasIncompletePrerequisites: false)
    ]
    await viewModel.loadTasks()

    await viewModel.markComplete(taskId: "t1")

    XCTAssertEqual(mockService.updateTaskStatusCallCount, 1)
    XCTAssertEqual(mockService.lastUpdateTaskId, "t1")
    XCTAssertEqual(mockService.lastUpdateStatus, .completed)
    XCTAssertTrue(viewModel.showSuccessMessage)
  }

  func testMarkComplete_flipsTaskBeforeServiceReturns() async {
    mockService.stubbedTasks = [
      TaskWithStatus(id: "t1", title: "Task", gradeLevel: 10, category: "c", required: true, hasIncompletePrerequisites: false)
    ]
    await viewModel.loadTasks()
    let gate = AsyncGate()
    mockService.updateTaskStatusGate = { await gate.wait() }

    let save = Task { await viewModel.markComplete(taskId: "t1") }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered, "the save never started")

    XCTAssertEqual(viewModel.tasks.first?.effectiveStatus, .completed)
    XCTAssertEqual(viewModel.completionCount, 1)
    gate.open()
    await save.value
  }

  func testMarkComplete_secondTapWhileSavingIsIgnored() async {
    mockService.stubbedTasks = [
      TaskWithStatus(id: "t1", title: "Task", gradeLevel: 10, category: "c", required: true, hasIncompletePrerequisites: false)
    ]
    await viewModel.loadTasks()
    let gate = AsyncGate()
    mockService.updateTaskStatusGate = { await gate.wait() }

    let save = Task { await viewModel.markComplete(taskId: "t1") }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered, "the save never started")
    await viewModel.markComplete(taskId: "t1")

    XCTAssertEqual(mockService.updateTaskStatusCallCount, 1)
    XCTAssertEqual(viewModel.completionCount, 1)
    gate.open()
    await save.value
  }

  func testMarkComplete_failureRollsBackAndSetsError() async {
    mockService.stubbedTasks = [
      TaskWithStatus(id: "t1", title: "Task", gradeLevel: 10, category: "c", required: true, hasIncompletePrerequisites: false)
    ]
    await viewModel.loadTasks()
    mockService.shouldThrowUpdateError = true

    await viewModel.markComplete(taskId: "t1")

    XCTAssertEqual(viewModel.tasks.first?.effectiveStatus, .notStarted)
    XCTAssertEqual(viewModel.errorMessage, "Failed to update task. Please try again.")
    XCTAssertFalse(viewModel.showSuccessMessage)
  }

  func testIsDimmed_onlySiblingsOfTheExpandedTaskAreDimmed() {
    XCTAssertFalse(viewModel.isDimmed(taskId: "t1"))

    viewModel.toggleExpanded(taskId: "t1")

    XCTAssertFalse(viewModel.isDimmed(taskId: "t1"))
    XCTAssertTrue(viewModel.isDimmed(taskId: "t2"))
  }

  func testToggleExpanded() {
    viewModel.toggleExpanded(taskId: "t1")
    XCTAssertEqual(viewModel.expandedTaskId, "t1")
    viewModel.toggleExpanded(taskId: "t1")
    XCTAssertNil(viewModel.expandedTaskId)
  }

  // MARK: - Edge cases: empty, all completed, nil deadline

  func testProgress_EmptyList_ZeroPercentage() async {
    mockService.stubbedTasks = []
    await viewModel.loadTasks()
    XCTAssertEqual(viewModel.progressCompleted, 0)
    XCTAssertEqual(viewModel.progressTotal, 0)
    XCTAssertEqual(viewModel.progressPercentage, 0)
  }

  func testProgress_AllCompleted_100Percentage() async {
    mockService.stubbedTasks = [
      TaskWithStatus(id: "t1", title: "A", gradeLevel: 10, category: "c", required: true, athleteTask: AthleteTaskStatus(taskId: "t1", userId: "u", status: .completed, completedAt: nil), hasIncompletePrerequisites: false),
      TaskWithStatus(id: "t2", title: "B", gradeLevel: 10, category: "c", required: true, athleteTask: AthleteTaskStatus(taskId: "t2", userId: "u", status: .completed, completedAt: nil), hasIncompletePrerequisites: false)
    ]
    await viewModel.loadTasks()
    XCTAssertEqual(viewModel.progressCompleted, 2)
    XCTAssertEqual(viewModel.progressTotal, 2)
    XCTAssertEqual(viewModel.progressPercentage, 100)
  }

  func testLoadTasks_Error_SetsErrorMessage() async {
    mockService.shouldThrowFetchError = true
    await viewModel.loadTasks()
    XCTAssertTrue(viewModel.tasks.isEmpty)
    XCTAssertNotNil(viewModel.errorMessage)
    XCTAssertTrue(viewModel.errorMessage?.contains("Failed to load") ?? false)
  }

  func testFilteredTasks_Sorting_RequiredFirstThenUrgencyThenAlpha() async {
    let ref = Calendar.current.startOfDay(for: Date())
    let in3 = Calendar.current.date(byAdding: .day, value: 3, to: ref)!
    let in10 = Calendar.current.date(byAdding: .day, value: 10, to: ref)!
    mockService.stubbedTasks = [
      TaskWithStatus(id: "opt", title: "Optional", gradeLevel: 10, category: "c", required: false, deadlineDate: in3, hasIncompletePrerequisites: false),
      TaskWithStatus(id: "req-urgent", title: "Required Urgent", gradeLevel: 10, category: "c", required: true, deadlineDate: in3, hasIncompletePrerequisites: false),
      TaskWithStatus(id: "req-upcoming", title: "Required Upcoming", gradeLevel: 10, category: "c", required: true, deadlineDate: in10, hasIncompletePrerequisites: false)
    ]
    await viewModel.loadTasks()
    let filtered = viewModel.filteredTasks
    XCTAssertEqual(filtered.count, 3)
    XCTAssertTrue(filtered[0].required)
    XCTAssertTrue(filtered[1].required)
    XCTAssertFalse(filtered[2].required)
    XCTAssertEqual(filtered[0].deadlineUrgency, .urgent)
    XCTAssertEqual(filtered[1].deadlineUrgency, .upcoming)
  }

  func testFilterPersistence_AfterLoadRestoresFromUserDefaults() async {
    mockService.stubbedTasks = [
      TaskWithStatus(id: "t1", title: "T1", gradeLevel: 10, category: "c", required: true, hasIncompletePrerequisites: false)
    ]
    await viewModel.loadTasks()
    viewModel.setStatusFilter(.completed)
    viewModel.setUrgencyFilter(.urgent)

    let keyStatus = "taskStatusFilter_athlete-1"
    let keyUrgency = "taskUrgencyFilter_athlete-1"
    XCTAssertEqual(UserDefaults.standard.string(forKey: keyStatus), TaskStatusFilter.completed.rawValue)
    XCTAssertEqual(UserDefaults.standard.string(forKey: keyUrgency), TaskUrgencyFilter.urgent.rawValue)

    UserDefaults.standard.removeObject(forKey: keyStatus)
    UserDefaults.standard.removeObject(forKey: keyUrgency)
  }

  func testMarkComplete_ParentMode_DoesNotCallService() async {
    let parentMember = FamilyMember(
      id: "parent-fm",
      userId: "parent-user",
      familyUnitId: "fu1",
      role: "parent",
      addedAt: nil,
      user: FamilyMemberUser(id: "parent-user", email: "p@test.com", fullName: "Parent", role: "parent")
    )
    let athleteMember = FamilyMember(
      id: "athlete-fm",
      userId: "athlete-1",
      familyUnitId: "fu1",
      role: "athlete",
      addedAt: nil,
      user: FamilyMemberUser(id: "athlete-1", email: "a@test.com", fullName: "Athlete", role: "athlete")
    )
    let mockFamily = MockFamilyService()
    mockFamily.stubbedCurrentMember = parentMember
    mockFamily.stubbedFamilyUnit = FamilyUnit(id: "fu1", createdByUserId: "athlete-1", familyName: "Family", familyCode: "CODE", codeGeneratedAt: nil, createdAt: "", updatedAt: "", homeLatitude: nil, homeLongitude: nil)
    mockFamily.stubbedFamilyMembers = [parentMember, athleteMember]

    let fm = FamilyManager(familyService: mockFamily, authManager: mockAuthManager)
    await fm.loadFamilyData()
    fm.selectAthlete("athlete-fm")

    let vm = TasksListViewModel(tasksService: mockService, authManager: mockAuthManager, familyManager: fm)
    mockService.stubbedTasks = [
      TaskWithStatus(id: "t1", title: "T1", gradeLevel: 10, category: "c", required: true, hasIncompletePrerequisites: false)
    ]
    await vm.loadTasks()
    XCTAssertTrue(vm.isViewingAsParent)

    await vm.markComplete(taskId: "t1")
    XCTAssertEqual(mockService.updateTaskStatusCallCount, 0)
  }
}
