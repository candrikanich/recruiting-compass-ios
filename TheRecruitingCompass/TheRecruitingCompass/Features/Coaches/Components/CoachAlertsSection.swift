import SwiftUI

/// Shows a banner when outreach to this coach is overdue.
struct CoachAlertsSection: View {
  let insights: CoachInsights

  var body: some View {
    if insights.overdueAlert, let days = insights.daysSinceContact {
      banner(
        icon: "exclamationmark.triangle.fill",
        tint: Color.Brand.red600, bg: Color.errorBackground, border: Color.errorBorder,
        title: "Urgent: outreach overdue",
        message: "No contact in \(days) days – reach out immediately to maintain connection.")
    }
  }

  @ViewBuilder
  private func banner(icon: String, tint: Color, bg: Color, border: Color,
                      title: LocalizedStringKey, message: LocalizedStringKey) -> some View {
    HStack(alignment: .top, spacing: 12) {
      Image(systemName: icon)
        .foregroundStyle(.white)
        .frame(width: 28, height: 28)
        .background(tint)
        .clipShape(Circle())
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text(title).font(.brand(.subheadline, weight: .bold)).foregroundStyle(tint)
        Text(message).font(.brand(.footnote)).foregroundStyle(.secondary)
      }
      Spacer(minLength: 0)
    }
    .padding(14)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(bg)
    .overlay(RoundedRectangle(cornerRadius: 12).stroke(border, lineWidth: 1))
    .clipShape(.rect(cornerRadius: 12))
    .accessibilityElement(children: .combine)
  }
}
