import Foundation

/// `school_added` / `coach_added`, matching web. Called from the services that insert the rows, after the
/// insert succeeds, so every UI path (and onboarding) is counted once and a failed insert is never counted.
enum RecordAnalytics {
  /// A school with no division omits the property rather than sending an empty value, as web does.
  static func schoolAdded(division: String?) {
    var properties: [String: Any] = [:]
    if let division, !division.isEmpty { properties["division"] = division }
    Analytics.capture("school_added", properties: properties)
  }

  static func coachAdded() {
    Analytics.capture("coach_added")
  }

  /// `interaction_logged`, matching web: the type only. Never the coach, school, subject or message.
  static func interactionLogged(type: String?) {
    Analytics.capture("interaction_logged", properties: type.map { ["type": $0] } ?? [:])
  }

  /// `next_up_opened`, matching web: which kind of step was opened and where it ranked. Nothing personal.
  static func nextUpOpened(_ item: NextUpItem, position: Int) {
    let (source, name): (String, String) = switch item.source {
    case .suggestion(let suggestion): ("suggestion", suggestion.ruleType)
    case .setup(let key): ("setup", key.rawValue)
    case .task: ("task", "timeline_task")
    case .readiness(let key): ("readiness", key.rawValue)
    }
    Analytics.capture("next_up_opened", properties: ["source": source, "item": name, "position": position])
  }

  static func parentDayOneOpened(_ step: ParentDayOne.Step, position: Int) {
    Analytics.capture(
      "next_up_opened", properties: ["source": "parent_day_one", "item": step.rawValue, "position": position])
  }

  /// `away_summary_shown` / `_opened` / `_dismissed`, matching web: which lines, never the counts or whose they are.
  static func awaySummaryShown(_ summary: AwaySummary) {
    let items = (summary.happened + summary.comingUp).map(\.kind.rawValue)
    Analytics.capture("away_summary_shown", properties: ["items": items])
  }

  static func awaySummaryOpened(_ line: AwaySummary.Line) {
    Analytics.capture("away_summary_opened", properties: ["item": line.kind.rawValue])
  }

  static func awaySummaryDismissed() {
    Analytics.capture("away_summary_dismissed")
  }

  /// `shared_item_received` / `_saved` / `_discarded`: the type, and which event fields were changed by name. Never the
  /// link, the title or anything from the page.
  static func sharedItemReceived(_ kind: SharedItem.Kind) {
    Analytics.capture("shared_item_received", properties: ["type": kind.rawValue])
  }

  static func sharedItemSaved(_ kind: SharedItem.Kind, editedFields: [String]) {
    var properties: [String: Any] = ["type": kind.rawValue]
    if kind == .event { properties["edited_fields"] = editedFields }
    Analytics.capture("shared_item_saved", properties: properties)
  }

  static func sharedItemDiscarded(_ kind: SharedItem.Kind) {
    Analytics.capture("shared_item_discarded", properties: ["type": kind.rawValue])
  }
}
