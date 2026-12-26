import SwiftUI

enum MoreMenuSection: String, CaseIterable, Identifiable {
  case timeline
  case calendar
  case documents
  case offers
  case performance
  case analytics
  case activity
  case inboundDrafts
  case sharedItems
  case helpCenter
  case publicProfile
  case notifications
  case settings

  var id: String { rawValue }

  var title: String {
    switch self {
    case .timeline: return String(localized: "Timeline")
    case .calendar: return String(localized: "Calendar")
    case .documents: return String(localized: "Documents")
    case .offers: return String(localized: "Offers")
    case .performance: return String(localized: "Performance")
    case .analytics: return String(localized: "Analytics")
    case .activity: return String(localized: "Activity history")
    case .inboundDrafts: return String(localized: "Forwarded emails")
    case .sharedItems: return String(localized: "Shared items")
    case .helpCenter: return String(localized: "Help center")
    case .publicProfile: return String(localized: "Public profile")
    case .notifications: return String(localized: "Notifications")
    case .settings: return String(localized: "Settings")
    }
  }

  var description: String {
    switch self {
    case .timeline: return String(localized: "Your recruiting steps, year by year")
    case .calendar: return String(localized: "Camps, visits, games, and deadlines")
    case .documents: return String(localized: "Transcripts, videos, and files")
    case .offers: return String(localized: "Scholarship and offer tracking")
    case .performance: return String(localized: "Stats, metrics, and progress")
    case .analytics: return String(localized: "Charts and recruiting insights")
    case .activity: return String(localized: "History of your recruiting activity")
    case .inboundDrafts: return String(localized: "Coach emails you forwarded, ready to review")
    case .sharedItems: return String(localized: "Camps, videos, and PDFs you shared from other apps")
    case .helpCenter: return String(localized: "Guides and FAQs for using the app")
    case .publicProfile: return String(localized: "Your shareable coach-facing profile")
    case .notifications: return String(localized: "Alerts and follow-up reminders")
    case .settings: return String(localized: "Account, plan, family, and athlete profile")
    }
  }

  var icon: String {
    switch self {
    case .timeline: return "clock"
    case .calendar: return "calendar"
    case .documents: return "doc"
    case .offers: return "gift"
    case .performance: return "chart.xyaxis.line"
    case .analytics: return "chart.pie"
    case .activity: return "list.bullet.rectangle"
    case .inboundDrafts: return "tray.and.arrow.down"
    case .sharedItems: return "square.and.arrow.down"
    case .helpCenter: return "questionmark.circle"
    case .publicProfile: return "person.crop.circle.badge.checkmark"
    case .notifications: return "bell"
    case .settings: return "gearshape"
    }
  }

  var color: Color {
    switch self {
    case .timeline: return Color.accentPrimary
    case .calendar: return Color.Category.gold
    case .documents: return Color.accentPrimary
    case .offers: return .green
    case .performance: return .orange
    case .analytics: return Color.Category.gold
    case .activity: return .accentPrimary
    case .inboundDrafts: return .accentPrimary
    case .sharedItems: return .accentPrimary
    case .helpCenter: return .accentPrimary
    case .publicProfile: return Color.Category.clay
    case .notifications: return .orange
    case .settings: return Color.iconGray
    }
  }

}
