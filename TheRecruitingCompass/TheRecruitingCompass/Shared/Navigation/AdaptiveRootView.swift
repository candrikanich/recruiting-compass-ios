import SwiftUI

/// Top-level navigation shell: `TabView` on iPhone (compact width), `NavigationSplitView`
/// with a persistent sidebar on iPad (regular width). Replaces `MainTabView` at the app
/// entry point; iPhone behavior is unchanged since compact width just delegates to it.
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

struct AdaptiveRootContent: View {
  @Binding var pendingPushDestination: NotificationDestination?
  @Environment(\.horizontalSizeClass) private var sizeClass
  @State private var selectedDestination: AppDestination? = .dashboard
  @State private var columnVisibility: NavigationSplitViewVisibility = .automatic
  @State private var coachesPrefilterSchoolId: String?
  @State private var dashboardViewModel = DashboardViewModel()
  @State private var emailVerificationBannerViewModel = EmailVerificationBannerViewModel()
  @State private var notificationsViewModel = NotificationsListViewModel()
  @State private var schoolsPath = NavigationPath()
  @State private var coachesPath = NavigationPath()
  @State private var interactionsPath = NavigationPath()
  // Type-erased: the Dashboard stack also pushes `DashboardDestination` values, which a `[MorePath]` path would drop.
  @State private var detailPath = NavigationPath()

  var body: some View {
    if sizeClass == .regular {
      iPadLayout
    } else {
      MainTabView(pendingPushDestination: $pendingPushDestination)
    }
  }

  @ViewBuilder
  private var iPadLayout: some View {
    NavigationSplitView(columnVisibility: $columnVisibility) {
      SidebarView(selection: sidebarSelection, unreadCount: notificationsViewModel.unreadCount)
    } detail: {
      detailView(for: selectedDestination ?? .dashboard)
    }
    .navigationSplitViewStyle(.prominentDetail)
    .background {
      keyboardShortcuts
    }
    .environment(\.switchTab, { tab in
      if let destination = appDestination(for: tab) { select(destination) }
    })
    .environment(\.filterCoachesBySchool, { schoolId in
      coachesPrefilterSchoolId = schoolId
      select(.coaches)
    })
    .environment(\.openMoreSection, { section in
      if let destination = AppDestination(rawValue: section.rawValue) { select(destination) }
    })
    .task {
      await notificationsViewModel.fetchNotifications()
    }
    .onChange(of: selectedDestination, initial: true) { _, destination in
      if let destination { Analytics.screen(destination.rawValue) }
    }
    .onChange(of: selectedDestination) {
      // Auto-dismiss sidebar only when it's overlaying content (portrait / smaller iPads).
      // When pinned alongside detail (13" landscape), `.automatic` keeps it visible.
      if columnVisibility == .all {
        columnVisibility = .detailOnly
      }
    }
    .onChange(of: pendingPushDestination) { _, destination in
      guard let destination else { return }
      pendingPushDestination = nil
      apply(SidebarRoute.route(for: destination))
    }
  }

  /// A sidebar pick starts its section at the root; a stale pushed screen from another section must not carry over.
  private var sidebarSelection: Binding<AppDestination?> {
    Binding(get: { selectedDestination }, set: { if let destination = $0 { select(destination) } })
  }

  private func select(_ destination: AppDestination) {
    selectedDestination = destination
    detailPath = NavigationPath()
  }

  private func apply(_ route: SidebarRoute) {
    selectedDestination = route.destination
    detailPath = NavigationPath(route.morePath)
    guard let id = route.recordId else { return }
    switch route.destination {
    case .schools: schoolsPath = NavigationPath([SchoolDestination.detail(id)])
    case .coaches: coachesPath = NavigationPath([CoachDestination.detail(id)])
    case .interactions: interactionsPath = NavigationPath([InteractionDestination.detail(id)])
    default: break
    }
  }

  /// Hidden buttons carrying ⌘1-⌘6 (main sidebar sections) and ⌘, (settings) so the
  /// keyboard shortcuts register with the responder chain without a visible control.
  @ViewBuilder
  private var keyboardShortcuts: some View {
    let mainItems = AppDestination.allCases.filter { $0.section == .main }
    ForEach(Array(mainItems.enumerated()), id: \.element) { index, destination in
      Button("") { select(destination) }
        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
        .hidden()
    }
    Button("") { select(.settings) }
      .keyboardShortcut(",", modifiers: .command)
      .hidden()
  }

  private func appDestination(for tab: AppTab) -> AppDestination? {
    switch tab {
    case .dashboard: return .dashboard
    case .schools: return .schools
    case .coaches: return .coaches
    case .interactions: return .interactions
    case .more: return nil
    }
  }

  // Schools/Coaches/Interactions each own an internal `NavigationStack(path:)` already —
  // wrapping them again here would double-nest (broken push behavior, double nav bar).
  // Every other destination has no stack of its own, so it needs one from us.
  @ViewBuilder
  private func detailView(for destination: AppDestination) -> some View {
    switch destination {
    case .schools:
      SchoolsListView(navigationPath: $schoolsPath)
    case .coaches:
      CoachesListView(prefilterSchoolId: $coachesPrefilterSchoolId, navigationPath: $coachesPath)
    case .interactions:
      InteractionsListView(navigationPath: $interactionsPath)
    default:
      NavigationStack(path: $detailPath) {
        Group {
          switch destination {
          case .dashboard:
            DashboardView(viewModel: dashboardViewModel, emailVerificationBannerViewModel: emailVerificationBannerViewModel)
              .activityNavigation()
              .navigationDestination(for: DashboardDestination.self) { dashboardDestination in
                dashboardDestinationView(for: dashboardDestination)
              }
          case .schools, .coaches, .interactions:
            EmptyView() // unreachable — handled above
          default:
            if let section = destination.moreSection {
              MoreSectionDestination(section: section, notificationsViewModel: notificationsViewModel)
            }
          }
        }
        .navigationDestination(for: MorePath.self) { morePath in
          MorePathDestination(morePath: morePath, notificationsViewModel: notificationsViewModel)
        }
      }
      // One stack per sidebar item, so switching items never shows another item's pushed screens.
      .id(destination)
    }
  }

  // .coaches/.schools/.interactions each own an internal `NavigationStack(path:)` already —
  // pushing them here (inside the dashboard's own NavigationStack) would double-nest. Instead,
  // switch the sidebar selection so the destination renders at the top level.
  @ViewBuilder
  private func dashboardDestinationView(for destination: DashboardDestination) -> some View {
    switch destination {
    case .coaches:
      Color.clear.onAppear { select(.coaches) }
    case .schools:
      Color.clear.onAppear { select(.schools) }
    case .interactions:
      Color.clear.onAppear { select(.interactions) }
    case .offers:
      OffersListView()
    case .accepted:
      OffersListView()
    case .aTier:
      Color.clear.onAppear { select(.schools) }
    case .suggestions:
      SuggestionsListView(viewModel: dashboardViewModel)
    case .familyManagement:
      FamilyManagementView()
    }
  }
}

#Preview {
  AdaptiveRootView()
    .environment(AuthManager.shared)
    .environment(FamilyManager.shared)
    .environment(EntitlementStore())
}
