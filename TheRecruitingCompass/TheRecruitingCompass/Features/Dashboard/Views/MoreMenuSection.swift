import SwiftUI

enum MoreMenuSection: String, CaseIterable, Identifiable {
  /// Phone widths only: the tab bar gives Interactions' slot to Search, so it opens from More (#836).
  case interactions
  case timeline
  case events
  case deadlines
  case documents
  case offers
  case performance
  case analytics
  case activity
  case inboundDrafts
  case helpCenter
  case publicProfile
  case notifications
  case settings

  var id: String { rawValue }

  var title: String {
    switch self {
    case .interactions: return String(localized: "Interactions")
    case .timeline: return String(localized: "Recruiting timeline")
    case .events: return String(localized: "Events")
    case .deadlines: return String(localized: "Deadlines")
    case .documents: return String(localized: "Documents")
    case .offers: return String(localized: "Offers")
    case .performance: return String(localized: "Performance")
    case .analytics: return String(localized: "Analytics")
    case .activity: return String(localized: "Activity history")
    case .inboundDrafts: return String(localized: "Coach emails")
    case .helpCenter: return String(localized: "Help center")
    case .publicProfile: return String(localized: "Public profile")
    case .notifications: return String(localized: "Notifications")
    case .settings: return String(localized: "Settings")
    }
  }

  var description: String {
    switch self {
    case .interactions: return String(localized: "Calls, emails, and visits with coaches")
    case .timeline: return String(localized: "Phases, milestones, and recruiting roadmap")
    case .events: return String(localized: "Camps, visits, and key dates")
    case .deadlines: return String(localized: "Application, visit, and recruiting deadlines")
    case .documents: return String(localized: "Transcripts, videos, and files")
    case .offers: return String(localized: "Scholarship and offer tracking")
    case .performance: return String(localized: "Stats, metrics, and progress")
    case .analytics: return String(localized: "Charts and recruiting insights")
    case .activity: return String(localized: "History of your recruiting activity")
    case .inboundDrafts: return String(localized: "Forwarded coach emails awaiting review")
    case .helpCenter: return String(localized: "Guides and FAQs for using the app")
    case .publicProfile: return String(localized: "Your shareable coach-facing profile")
    case .notifications: return String(localized: "Alerts and follow-up reminders")
    case .settings: return String(localized: "Account, plan, family, and player details")
    }
  }

  var icon: String {
    switch self {
    case .interactions: return "bubble.left.and.bubble.right"
    case .timeline: return "clock"
    case .events: return "calendar"
    case .deadlines: return "exclamationmark.circle"
    case .documents: return "doc"
    case .offers: return "gift"
    case .performance: return "chart.xyaxis.line"
    case .analytics: return "chart.pie"
    case .activity: return "list.bullet.rectangle"
    case .inboundDrafts: return "tray.and.arrow.down"
    case .helpCenter: return "questionmark.circle"
    case .publicProfile: return "person.crop.circle.badge.checkmark"
    case .notifications: return "bell"
    case .settings: return "gearshape"
    }
  }

  var color: Color {
    switch self {
    case .interactions: return Color.Category.clay
    case .timeline: return Color.accentPrimary
    case .events: return Color.Category.gold
    case .deadlines: return .red
    case .documents: return Color.accentPrimary
    case .offers: return .green
    case .performance: return .orange
    case .analytics: return Color.Category.gold
    case .activity: return .accentPrimary
    case .inboundDrafts: return .accentPrimary
    case .helpCenter: return .accentPrimary
    case .publicProfile: return Color.Category.clay
    case .notifications: return .orange
    case .settings: return Color.iconGray
    }
  }

}
