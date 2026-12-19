import SwiftUI

/// Top-level navigation shell: one `TabView` in the `sidebarAdaptable` style. It shows a tab bar plus a
/// More tab on compact widths and on iPhone, and a sidebar with every destination on iPad. Because it is one
/// view tree, a size-class change (iPad Split View, Stage Manager, iPhone Duo fold) keeps each tab's state.
struct AdaptiveRootView: View {
  @Binding var pendingPushDestination: NotificationDestination?
  @Environment(FamilyManager.self) private var familyManager

  init(pendingPushDestination: Binding<NotificationDestination?> = .constant(nil)) {
    self._pendingPushDestination = pendingPushDestination
  }

  var body: some View {
    // Keyed on the family switch so the content below, @State view models included, is rebuilt and reloads
    // for the newly selected family. The state must live in the keyed child: `.id` can't reset its own view's @State.
    AdaptiveRootContent(pendingPushDestination: $pendingPushDestination)
      .id(familyManager.familySwitchCount)
  }
}

/// TabView selection: every destination, plus the More tab that only exists in the tab bar.
enum RootTab: Hashable {
  case destination(AppDestination)
  case search
  case more

  /// The main destinations that get a tab. On compact widths Interactions gives its slot to Search and opens
  /// from More, so the bar stays at five items; a sixth brings back the system overflow list (#848, #836).
  static func tabDestinations(_ main: [AppDestination], showsSidebar: Bool) -> [AppDestination] {
    showsSidebar ? main : main.filter { $0 != .interactions }
  }

  /// Sections that get tabs of their own. Only the sidebar lists them: in a compact tab bar,
  /// `.defaultVisibility(.hidden, for: .tabBar)` still let them overflow into the system's own More list
  /// (seen on iPhone Duo), which nested the app's More menu inside a second one. Compact widths reach them
  /// through the More tab instead.
  static func secondarySections(showsSidebar: Bool) -> [AppDestination.SidebarSection] {
    showsSidebar ? AppDestination.SidebarSection.allCases.filter { $0 != .main } : []
  }

  var screenName: String {
    switch self {
    case .destination(let destination): return destination.rawValue
    case .search: return "search"
    case .more: return AppTab.more.screenName
    }
  }
}

struct AdaptiveRootContent: View {
  @Binding var pendingPushDestination: NotificationDestination?
  @Environment(\.horizontalSizeClass) private var sizeClass
  @Environment(FeatureFlagStore.self) private var featureFlags: FeatureFlagStore?
  @State private var selection: RootTab = .destination(.dashboard)
  @State private var dashboardViewModel = DashboardViewModel()
  @State private var emailVerificationBannerViewModel = EmailVerificationBannerViewModel()
  @State private var notificationsViewModel = NotificationsListViewModel()
  @State private var coachesPrefilterSchoolId: String?
  @State private var coachesViewId = 0
  // Type-erased: the Dashboard stack pushes `DashboardDestination` values, and sidebar stacks push
  // `MorePath` and each feature's own destination types.
  @State private var dashboardPath = NavigationPath()
  @State private var schoolsPath = NavigationPath()
  @State private var coachesPath = NavigationPath()
  @State private var interactionsPath = NavigationPath()
  @State private var sidebarPaths: [AppDestination: NavigationPath] = [:]
  @State private var morePath: [MorePath] = []
  @State private var moreVisibleSection: MoreMenuSection?

  /// The system shows a sidebar only on iPad at regular width; iPhone (Duo inner display included) keeps the
  /// tab bar. Programmatic navigation to a non-tab destination must know which of the two holds it.
  private var showsSidebar: Bool {
    sizeClass == .regular && DeviceIdiom.isPad
  }

  private var tabDestinations: [AppDestination] {
    RootTab.tabDestinations(AppDestination.SidebarSection.main.destinations(flags: featureFlags), showsSidebar: showsSidebar)
  }

  var body: some View {
    TabView(selection: $selection) {
      ForEach(tabDestinations) { destination in
        Tab(LocalizedStringKey(destination.label), systemImage: destination.systemImage, value: RootTab.destination(destination)) {
          mainTabContent(for: destination)
        }
      }

      Tab("Search", systemImage: "magnifyingglass", value: RootTab.search, role: .search) {
        GlobalSearchView { navigate(to: $0) }
      }

      Tab("More", systemImage: "ellipsis.circle", value: RootTab.more) {
        MoreMenuView(
          notificationsViewModel: notificationsViewModel,
          path: $morePath,
          visibleSection: $moreVisibleSection)
      }
      .defaultVisibility(.hidden, for: .sidebar)

      ForEach(RootTab.secondarySections(showsSidebar: showsSidebar), id: \.self) { section in
        TabSection(section.header ?? "") {
          ForEach(section.destinations(flags: featureFlags)) { destination in
            Tab(LocalizedStringKey(destination.label), systemImage: destination.systemImage, value: RootTab.destination(destination)) {
              sidebarContent(for: destination)
            }
            .badge(destination == .notifications ? notificationsViewModel.unreadCount : 0)
          }
        }
        .defaultVisibility(.hidden, for: .tabBar)
      }
    }
    .tabViewStyle(.sidebarAdaptable)
    .defaultAdaptableTabBarPlacement(.sidebar)
    .tabViewSidebarBottomBar {
      SidebarProfileButton { show(.settings) }
    }
    .focusedSceneValue(\.selectAppDestination, { switchTo($0) })
    .environment(\.switchTab, { tab in
      switch tab {
      case .dashboard: switchTo(.dashboard)
      case .schools: switchTo(.schools)
      case .coaches: switchTo(.coaches)
      case .interactions: switchTo(.interactions)
      case .more: selection = showsSidebar ? .destination(.dashboard) : .more
      }
    })
    .environment(\.filterCoachesBySchool, { schoolId in
      coachesPrefilterSchoolId = schoolId
      coachesPath = NavigationPath()
      coachesViewId += 1
      selection = .destination(.coaches)
    })
    .environment(\.openMoreSection, { section in
      if let destination = AppDestination(rawValue: section.rawValue) { show(destination) }
    })
    .task {
      await notificationsViewModel.fetchNotifications()
    }
    .onChange(of: selection, initial: true) { _, tab in
      Analytics.screen(tab.screenName)
    }
    .onChange(of: showsSidebar) { _, sidebar in
      selection = RootTab.adapted(selection, toSidebar: sidebar, moreSection: moreVisibleSection, morePath: &morePath)
    }
    .onChange(of: pendingPushDestination) { _, destination in
      guard let destination else { return }
      pendingPushDestination = nil
      navigate(to: SidebarRoute.route(for: destination))
    }
  }

  // MARK: - Navigation

  /// Switching to a main tab keeps whatever that tab had open, as tapping it in the tab bar does.
  private func switchTo(_ destination: AppDestination) {
    if tabDestinations.contains(destination) {
      selection = .destination(destination)
    } else {
      show(destination)
    }
  }

  /// Opens a destination at its root, wherever the current layout keeps it.
  private func show(_ destination: AppDestination) {
    navigate(to: SidebarRoute(destination: destination))
  }

  private func navigate(to route: SidebarRoute) {
    let destination = route.destination
    switch destination {
    case .dashboard:
      dashboardPath = NavigationPath(route.morePath)
    case .schools:
      schoolsPath = route.recordId.map { NavigationPath([SchoolDestination.detail($0)]) } ?? NavigationPath()
    case .coaches:
      coachesPath = route.recordId.map { NavigationPath([CoachDestination.detail($0)]) } ?? NavigationPath()
    case .interactions where !showsSidebar:
      morePath = [.section(.interactions)] + (route.recordId.map { [.interactionDetail(interactionId: $0)] } ?? [])
      selection = .more
      return
    case .interactions:
      interactionsPath = route.recordId.map { NavigationPath([InteractionDestination.detail($0)]) } ?? NavigationPath()
    default:
      guard !showsSidebar, let section = destination.moreSection else {
        sidebarPaths[destination] = NavigationPath(route.morePath)
        selection = .destination(destination)
        return
      }
      morePath = [.section(section)] + route.morePath
      selection = .more
      return
    }
    selection = .destination(destination)
  }

  private func sidebarPath(for destination: AppDestination) -> Binding<NavigationPath> {
    Binding(
      get: { sidebarPaths[destination] ?? NavigationPath() },
      set: { sidebarPaths[destination] = $0 })
  }

  // MARK: - Content

  // Schools/Coaches/Interactions each own an internal `NavigationStack(path:)` already —
  // wrapping them again here would double-nest (broken push behavior, double nav bar).
  @ViewBuilder
  private func mainTabContent(for destination: AppDestination) -> some View {
    switch destination {
    case .schools:
      SchoolsListView(navigationPath: $schoolsPath)
    case .coaches:
      CoachesListView(prefilterSchoolId: $coachesPrefilterSchoolId, navigationPath: $coachesPath)
        .id(coachesViewId)
    case .interactions:
      InteractionsListView(navigationPath: $interactionsPath)
    default:
      NavigationStack(path: $dashboardPath) {
        DashboardView(viewModel: dashboardViewModel, emailVerificationBannerViewModel: emailVerificationBannerViewModel)
          .activityNavigation()
          .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
              NotificationsBellButton(unreadCount: notificationsViewModel.unreadCount) { show(.notifications) }
            }
          }
          .navigationDestination(for: DashboardDestination.self) { destination in
            dashboardDestinationView(for: destination)
          }
          .navigationDestination(for: MorePath.self) { morePath in
            MorePathDestination(morePath: morePath, notificationsViewModel: notificationsViewModel)
          }
      }
    }
  }

  @ViewBuilder
  private func sidebarContent(for destination: AppDestination) -> some View {
    if let section = destination.moreSection {
      NavigationStack(path: sidebarPath(for: destination)) {
        MoreSectionDestination(section: section, notificationsViewModel: notificationsViewModel)
          .navigationDestination(for: MorePath.self) { morePath in
            MorePathDestination(morePath: morePath, notificationsViewModel: notificationsViewModel)
          }
      }
    }
  }

  @ViewBuilder
  private func dashboardDestinationView(for destination: DashboardDestination) -> some View {
    switch destination {
    case .offers, .accepted:
      OffersListView()
    case .suggestions:
      SuggestionsListView(viewModel: dashboardViewModel)
    case .familyManagement:
      FamilyManagementView()
    }
  }
}

extension RootTab {
  /// Keeps the person's place when the layout switches between the tab bar and the sidebar. A sidebar-only
  /// destination moves into the More tab, and the More tab's open section becomes its sidebar item. Screens
  /// pushed below a section's root are not carried across; the four main tabs keep their full stacks.
  static func adapted(
    _ selection: RootTab, toSidebar sidebar: Bool, moreSection: MoreMenuSection?, morePath: inout [MorePath]
  ) -> RootTab {
    switch selection {
    case .more where sidebar:
      return .destination(moreSection.flatMap { AppDestination(rawValue: $0.rawValue) } ?? .dashboard)
    case .destination(let destination) where !sidebar:
      guard let section = destination.moreSection else { return selection }
      morePath = [.section(section)]
      return .more
    default:
      return selection
    }
  }
}

/// Dashboard toolbar entry to the notifications list, carrying the unread count that used to sit on the More tab.
private struct NotificationsBellButton: View {
  let unreadCount: Int
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: unreadCount > 0 ? "bell.badge" : "bell")
        .symbolRenderingMode(unreadCount > 0 ? .multicolor : .monochrome)
    }
    .accessibilityLabel(
      unreadCount > 0
        ? String(localized: "Notifications, \(unreadCount) unread")
        : String(localized: "Notifications"))
    .accessibilityIdentifier("dashboard.notificationsButton")
  }
}

/// The signed-in person, pinned under the sidebar; opens Settings, where the account lives.
private struct SidebarProfileButton: View {
  @Environment(AuthManager.self) private var authManager
  let action: () -> Void

  var body: some View {
    if let user = authManager.user {
      Button(action: action) {
        HStack(spacing: 12) {
          Circle()
            .fill(Color.accentColor.opacity(0.2))
            .frame(width: 32, height: 32)
            .overlay {
              Text(Self.initials(for: user))
                .font(.brand(.caption, weight: .bold))
                .foregroundStyle(Color.accentColor)
            }
            .accessibilityHidden(true)
          VStack(alignment: .leading, spacing: 2) {
            Text(user.fullName ?? user.email)
              .font(.brand(.subheadline, weight: .medium))
              .foregroundStyle(.primary)
            Text(user.email)
              .font(.brand(.caption2))
              .foregroundStyle(.secondary)
          }
          Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityElement(children: .combine)
      .accessibilityLabel(String(localized: "Profile: \(user.fullName ?? user.email)"))
      .accessibilityHint(String(localized: "Opens Settings"))
    }
  }

  static func initials(for user: User) -> String {
    guard let name = user.fullName, !name.isEmpty else {
      return String(user.email.prefix(2)).uppercased()
    }
    let words = name.split(separator: " ").prefix(2)
    return words.compactMap { $0.first.map { String($0).uppercased() } }.joined()
  }
}

#Preview {
  AdaptiveRootView()
    .environment(AuthManager.shared)
    .environment(FamilyManager.shared)
    .environment(EntitlementStore())
}
