import Foundation

enum MorePath: Hashable {
  case section(MoreMenuSection)
  /// Calendar opened already filtered, from a count on Home.
  case calendar(CalendarFilter)
  case eventDetail(eventId: String)
  case offerDetail(offerId: String)
  case helpSection(slug: String)
  case familyManagement
  /// Settings > Player details, opened on its Inbox tab (a `profile_contact` notification).
  case playerDetailsInbox
  /// Opened from Documents, or from a letter reminder.
  case recommendationLetters
}

extension MorePath {
  /// Analytics screen name for a More-menu destination. Detail pages return nil: their
  /// section was already recorded when it was opened.
  var screenName: String? {
    switch self {
    case .section(let section): return section.rawValue
    case .calendar: return MoreMenuSection.calendar.rawValue
    case .familyManagement: return "familyManagement"
    case .playerDetailsInbox: return "playerDetailsInbox"
    case .recommendationLetters: return "recommendationLetters"
    case .eventDetail, .offerDetail, .helpSection: return nil
    }
  }
}
