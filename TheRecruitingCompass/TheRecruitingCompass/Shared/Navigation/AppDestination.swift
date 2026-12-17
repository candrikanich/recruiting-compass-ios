import SwiftUI

enum AppDestination: String, CaseIterable, Identifiable {
  // Main
  case dashboard, schools, coaches, interactions, timeline, events
  // More
  case performance, offers, analytics, documents, deadlines, activity, inboundDrafts
  // Bottom
  case notifications, publicProfile, settings, helpCenter

  var id: String { rawValue }

  var section: SidebarSection {
    switch self {
    case .dashboard, .schools, .coaches, .interactions, .timeline, .events:
      return .main
    case .performance, .offers, .analytics, .documents, .deadlines, .activity, .inboundDrafts:
      return .more
    case .notifications, .publicProfile, .settings, .helpCenter:
      return .bottom
    }
  }

  var label: String {
    switch self {
    case .dashboard: return "Dashboard"
    case .schools: return "Schools"
    case .coaches: return "Coaches"
    case .interactions: return "Interactions"
    case .timeline: return "Timeline"
    case .events: return "Events"
    case .performance: return "Performance"
    case .offers: return "Offers"
    case .analytics: return "Analytics"
    case .documents: return "Documents"
    case .deadlines: return "Deadlines"
    case .activity: return "Activity"
    case .inboundDrafts: return "Coach emails"
    case .notifications: return "Notifications"
    case .publicProfile: return "Public profile"
    case .settings: return "Settings"
    case .helpCenter: return "Help center"
    }
  }

  var systemImage: String {
    switch self {
    case .dashboard: return "house"
    case .schools: return "building.2"
    case .coaches: return "person.2"
    case .interactions: return "bubble.left.and.bubble.right"
    case .timeline: return "clock"
    case .events: return "calendar"
    case .performance: return "chart.bar"
    case .offers: return "envelope.open"
    case .analytics: return "chart.line.uptrend.xyaxis"
    case .documents: return "doc.text"
    case .deadlines: return "exclamationmark.circle"
    case .activity: return "list.bullet.rectangle"
    case .inboundDrafts: return "tray.and.arrow.down"
    case .notifications: return "bell"
    case .publicProfile: return "person.crop.circle.badge.checkmark"
    case .settings: return "gear"
    case .helpCenter: return "questionmark.circle"
    }
  }

  /// The More-menu section that shows the same screen, so iPhone and iPad open one view per destination.
  /// nil for the four tab destinations, which have no More-menu row.
  var moreSection: MoreMenuSection? { MoreMenuSection(rawValue: rawValue) }

  enum SidebarSection: String, CaseIterable {
    case main, more, bottom

    var header: String? {
      switch self {
      case .main: return nil
      case .more: return "More"
      case .bottom: return nil
      }
    }
  }
}

/// Where a push tap lands in the sidebar layout: the sidebar item, plus what to push in its stack.
struct SidebarRoute: Equatable {
  let destination: AppDestination
  var morePath: [MorePath] = []
  /// Detail id for Schools, Coaches and Interactions, which own their own typed navigation paths.
  var recordId: String?

  /// Mirrors `MainTabView.navigate(to:)` so a push opens the same screen on iPhone and iPad.
  static func route(for notification: NotificationDestination) -> SidebarRoute {
    switch notification {
    case .schoolDetail(let id): return SidebarRoute(destination: .schools, recordId: id)
    case .coachDetail(let id): return SidebarRoute(destination: .coaches, recordId: id)
    case .interactionDetail(let id): return SidebarRoute(destination: .interactions, recordId: id)
    case .offerDetail(let id): return SidebarRoute(destination: .offers, morePath: [.offerDetail(offerId: id)])
    case .eventDetail(let id): return SidebarRoute(destination: .events, morePath: [.eventDetail(eventId: id)])
    case .inboundDraftsList: return SidebarRoute(destination: .inboundDrafts)
    case .familyManagement: return SidebarRoute(destination: .settings, morePath: [.familyManagement])
    case .profileContacts: return SidebarRoute(destination: .publicProfile)
    case .notificationsList: return SidebarRoute(destination: .notifications)
    }
  }
}
