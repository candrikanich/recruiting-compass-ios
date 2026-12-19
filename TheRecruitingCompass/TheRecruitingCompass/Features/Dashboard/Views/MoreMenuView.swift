//
//  MoreMenuView.swift
//  TheRecruitingCompass
//
//  Custom "More" menu to avoid iOS TabView overflow double nav bar.
//  Path-based NavigationStack to avoid nested stack issues with Events.
//  Styled like Settings with section headers and icon rows.
//

import SwiftUI

struct MoreMenuView: View {
  @State private var path = NavigationPath()
  @Binding var externalPath: [MorePath]
  /// The section on screen, nil at the menu root; lets the root move it to the sidebar on a size change.
  @Binding var visibleSection: MoreMenuSection?
  var notificationsViewModel: NotificationsListViewModel
  @Environment(FeatureFlagStore.self) private var featureFlags: FeatureFlagStore?

  init(
    notificationsViewModel: NotificationsListViewModel,
    path: Binding<[MorePath]>? = nil,
    visibleSection: Binding<MoreMenuSection?>? = nil
  ) {
    self.notificationsViewModel = notificationsViewModel
    self._externalPath = path ?? .constant([])
    self._visibleSection = visibleSection ?? .constant(nil)
  }

  var body: some View {
    NavigationStack(path: $path) {
      moreMenuList
        .navigationTitle("More")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { visibleSection = nil }
        .navigationDestination(for: MorePath.self) { morePath in
          MorePathDestination(morePath: morePath, notificationsViewModel: notificationsViewModel)
            .onAppear {
              if case .section(let section) = morePath { visibleSection = section }
              if let name = morePath.screenName { Analytics.screen(name) }
            }
        }
    }
    // initial: a path set before this tab was first built (a push tap, or a size change) still applies.
    .onChange(of: externalPath, initial: true) { _, newPath in
      guard !newPath.isEmpty else { return }
      path = NavigationPath()
      newPath.forEach { path.append($0) }
      externalPath = []
    }
  }

  /// Same items and grouping as the iPad sidebar, so the two layouts never drift apart.
  @ViewBuilder
  private var moreMenuList: some View {
    List {
      ForEach(AppDestination.SidebarSection.allCases.filter { $0 != .main }, id: \.self) { section in
        menuSectionView(section.header ?? "", items: Self.items(in: section, flags: featureFlags))
      }
    }
  }

  /// The sidebar group's rows, with Interactions first under Recruiting: the phone tab bar has no Interactions tab.
  @MainActor
  static func items(in section: AppDestination.SidebarSection, flags: FeatureFlagStore?) -> [MoreMenuSection] {
    let rows = section.destinations(flags: flags).compactMap(\.moreSection)
    return section == .recruiting ? [.interactions] + rows : rows
  }

  @ViewBuilder
  private func menuSectionView(_ header: String, items: [MoreMenuSection]) -> some View {
    Section(header) {
      ForEach(items) { (item: MoreMenuSection) in
        MoreMenuSectionRow(section: item, unreadCount: notificationsViewModel.unreadCount)
      }
    }
  }
}

// MARK: - More Menu Section Row (breaks up type-checker complexity)
private struct MoreMenuSectionRow: View {
  let section: MoreMenuSection
  let unreadCount: Int

  var body: some View {
    NavigationLink(value: MorePath.section(section)) {
      MoreMenuRow(
        icon: section.icon,
        title: section.title,
        description: section.description,
        color: section.color,
        badgeCount: section == .notifications && unreadCount > 0 ? unreadCount : nil
      )
    }
    .accessibilityLabel(String(localized: "\(section.title)"))
    .accessibilityHint("Opens \(section.title)")
  }
}

// MARK: - More Menu Row (matches Settings row style)
private struct MoreMenuRow: View {
  let icon: String
  let title: String
  let description: String
  let color: Color
  var badgeCount: Int?

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: icon)
        .font(.brand(.title3))
        .foregroundStyle(.white)
        .frame(width: 36, height: 36)
        .background(color)
        .clipShape(.rect(cornerRadius: 8))
        .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: 4) {
        HStack {
          Text(title)
            .font(.brand(.body))
            .fontWeight(.medium)
            .foregroundStyle(.primary)
          if let count = badgeCount {
            Text("\(count)")
              .font(.brand(.caption))
              .fontWeight(.semibold)
              .foregroundStyle(.white)
              .padding(.horizontal, 8)
              .padding(.vertical, 4)
              .background(Color.Brand.red600)
              .clipShape(Capsule())
          }
        }
        Text(description)
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
          .lineLimit(2)
      }
    }
    .padding(.vertical, 4)
    .accessibilityElement(children: .combine)
    .accessibilityLabel(badgeCount.map { String(localized: "\(title), \($0) unread") } ?? String(localized: "\(title): \(description)"))
  }
}

#Preview {
  MoreMenuView(notificationsViewModel: NotificationsListViewModel())
    .environment(AuthManager.shared)
    .environment(FamilyManager.shared)
    .environment(EntitlementStore())
}
