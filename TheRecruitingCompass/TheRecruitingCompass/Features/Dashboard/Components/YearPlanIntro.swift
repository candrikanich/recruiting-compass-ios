import SwiftUI

/// How the year-by-year plan works, said once inside Next up. Web shows the same words (`YearPlanIntro.vue`), and a
/// "Got it" on either platform closes it on both: change the copy or the key on both or neither.
struct YearPlanIntro: View {
  static let promptKey = "year_plan"

  let lines: [String]
  let onDismiss: () -> Void

  init(
    phase: TimelinePhase?, showsPace: Bool, isParent: Bool, athleteName: String?, onDismiss: @escaping () -> Void
  ) {
    lines = Self.lines(phase: phase, showsPace: showsPace, isParent: isParent, athleteName: athleteName)
    self.onDismiss = onDismiss
  }

  /// `phase` is `nil` when there is no graduation year on file.
  static func lines(phase: TimelinePhase?, showsPace: Bool, isParent: Bool, athleteName: String?) -> [String] {
    var lines = [
      String(localized: "Each school year has its own steps.") + yearSentence(phase, isParent: isParent, athleteName: athleteName),
      String(localized: "Next up shows what to do now.")
    ]
    if showsPace {
      lines.append(String(localized: "Pace comes from finished tasks and coach conversations."))
    }
    return lines
  }

  private static func yearSentence(_ phase: TimelinePhase?, isParent: Bool, athleteName: String?) -> String {
    guard let phase else { return " " + String(localized: "Add a graduation year to see the right ones.") }
    guard phase != .committed else { return "" }
    let year = phase.displayLabel.lowercased()
    guard isParent else { return " " + String(localized: "Yours is \(year).") }
    return " " + String(localized: "\(athleteName ?? String(localized: "Your athlete")) is in \(year).")
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      ForEach(lines, id: \.self) { line in
        Text(line)
          .font(.brand(.subheadline))
          .foregroundStyle(.primary)
      }
      Button(action: onDismiss) {
        Text("Got it")
          .font(.brand(.subheadline, weight: .semibold))
          .foregroundStyle(Color.accentPrimary)
          .frame(minWidth: 44, minHeight: 44, alignment: .leading)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("year-plan-dismiss")
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color(.secondarySystemBackground))
    .clipShape(.rect(cornerRadius: 10))
  }
}
