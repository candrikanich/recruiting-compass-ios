import Foundation

/// Which coach message goals athletes pick and finish, matching web. Never a message's words, names or school.
enum MessageGoalAnalytics {
  static func opened(suggested: MessageGoal?) {
    Analytics.capture("message_goals_opened", properties: suggested.map { ["suggested": $0.rawValue] } ?? [:])
  }

  static func picked(_ goal: String, suggested: Bool) {
    Analytics.capture("message_goal_picked", properties: ["goal": goal, "suggested": suggested])
  }

  static func handedOff(
    goal: String, channel: String, variant: String?, addOns: [String],
    intro: (closing: String, standout: String)? = nil) {
    var properties: [String: Any] = ["goal": goal, "channel": channel, "add_ons": addOns]
    if let variant { properties["variant"] = variant }
    if let intro { properties.merge(["closing": intro.closing, "standout": intro.standout]) { $1 } }
    Analytics.capture("message_opened", properties: properties)
  }
}
