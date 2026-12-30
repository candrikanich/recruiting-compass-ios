import Foundation

/// What an athlete can lead the subject line with. Only details already on their profile, so
/// there's nothing here to make up.
///
/// Ported from web `domain/outreach/standouts.ts`. Both run the cases in
/// `message-goal-cases.json`, so change the rules on both or neither.
struct SubjectStandout: Equatable, Hashable, Identifiable, Sendable {
  let id: String
  let text: String

  /// Longer than this and a phone's inbox is likely to cut the subject off.
  private static let phoneSubjectLength = 50

  static func mayTruncateOnPhone(_ subject: String) -> Bool { subject.count > phoneSubjectLength }

  static func options(metrics: [TemplateMetricRow], resolved: [String: String]) -> [SubjectStandout] {
    func value(_ key: String) -> String? { resolved[key].flatMap { $0.isEmpty ? nil : $0 } }
    var options = TemplateComputed.metricStandouts(metrics)
    if let gpa = value("gpaUnweighted") { options.append(.init(id: "gpa", text: "\(gpa) GPA")) }
    if let label = value("testLabel"), let score = value("testScore") {
      options.append(.init(id: "test", text: "\(label) \(score)"))
    }
    return options
  }
}
