import SwiftUI

/// What to look at before sending. Blocks stay until they're fixed; warnings can be dismissed.
/// Mirrors web `PreSendCheck.vue`.
struct PreSendCheckSection: View {
  let issues: [PreSendIssue]

  @State private var dismissed: Set<PreSendIssue.ID> = []
  @State private var ticked: Set<String> = []

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Before you send")
        .font(.brand(.headline))
        .accessibilityAddTraits(.isHeader)
      ForEach(issues.filter { !dismissed.contains($0.id) }) { issue in
        row(issue)
      }
      ForEach(PreSendCheck.selfChecks, id: \.self) { item in
        Toggle(item, isOn: Binding(
          get: { ticked.contains(item) },
          set: { if $0 { ticked.insert(item) } else { ticked.remove(item) } }))
          .font(.brand(.subheadline))
          .frame(minHeight: 44)
      }
    }
  }

  private func row(_ issue: PreSendIssue) -> some View {
    let isBlock = issue.severity == .block
    return HStack(alignment: .firstTextBaseline, spacing: 12) {
      Label {
        Text(isBlock ? String(localized: "Fix this to send: \(issue.message)") : issue.message)
      } icon: {
        Image(systemName: isBlock ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
          .accessibilityHidden(true)
      }
      .font(.brand(.caption, weight: .medium))
      .foregroundStyle(isBlock ? Color.errorRed : Color.warningOrange)
      .frame(maxWidth: .infinity, alignment: .leading)
      if !isBlock {
        Button("Dismiss") { dismissed.insert(issue.id) }
          .font(.brand(.caption, weight: .medium))
          .frame(minHeight: 44)
          .accessibilityLabel("Dismiss: \(issue.message)")
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("preSend-\(issue.kind)")
  }
}
