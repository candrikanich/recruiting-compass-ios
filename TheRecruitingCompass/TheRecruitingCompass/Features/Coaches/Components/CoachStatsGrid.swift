import SwiftUI

/// Three KPI cards (Days since / Interactions / Most used so far), driven by
/// `CoachInsights`. Each card is a consistent label / value / sub-line stack.
struct CoachStatsGrid: View {
  let insights: CoachInsights

  @Environment(\.sizeCategory) private var sizeCategory

  var body: some View {
    // Three across is too narrow for the labels at larger text sizes.
    let layout = sizeCategory >= .extraLarge
      ? AnyLayout(VStackLayout(spacing: 12))
      : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
    layout {
      daysSinceCard
      interactionsCard
      mostUsedCard
    }
    .fixedSize(horizontal: false, vertical: true)
  }

  @ViewBuilder private var daysSinceCard: some View {
    let overdue = insights.isOverdue
    card(
      label: "Days since",
      value: insights.daysSinceContact.map { "\($0)" } ?? "—",
      valueColor: overdue ? Color.Brand.red600 : .primary,
      highlighted: overdue
    ) {
      if overdue {
        subPill("OVERDUE", text: .white, background: Color.Brand.red500)
      } else {
        subPill(daysSinceSubtitle, text: .secondary, background: Color(uiColor: .systemGray5))
      }
    }
  }

  private var daysSinceSubtitle: LocalizedStringKey {
    guard let days = insights.daysSinceContact else { return "no contact" }
    if days == 0 { return "today" }
    return "days ago"
  }

  @ViewBuilder private var interactionsCard: some View {
    card(
      label: "Interactions",
      value: "\(insights.totalInteractions)",
      valueColor: .primary,
      highlighted: false
    ) {
      subPill("\(insights.totalInteractions) logged", text: Color.accentPrimary, background: Color.Brand.forest100)
    }
  }

  @ViewBuilder private var mostUsedCard: some View {
    card(
      label: "Most used so far",
      labelLines: 3,
      value: insights.mostUsedChannel?.displayName ?? "—",
      valueColor: .primary,
      highlighted: false
    ) {
      subPill("\(insights.responseRate)% rate", text: Color.Brand.emerald600, background: Color.Brand.emerald100)
    }
  }

  @ViewBuilder
  private func subPill(_ text: LocalizedStringKey, text textColor: Color, background: Color) -> some View {
    Text(text)
      .font(.brand(.caption2, weight: .bold))
      .foregroundStyle(textColor)
      .lineLimit(1)
      .minimumScaleFactor(0.7)
      .padding(.horizontal, 8).padding(.vertical, 3)
      .background(background)
      .clipShape(Capsule())
  }

  @ViewBuilder
  private func card<Sub: View>(
    label: LocalizedStringKey, labelLines: Int = 1, value: String, valueColor: Color,
    highlighted: Bool, @ViewBuilder sub: () -> Sub
  ) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(label)
        .font(.brand(.caption2, weight: .bold))
        .textCase(.uppercase)
        .foregroundStyle(.secondary)
        .lineLimit(labelLines)
        .minimumScaleFactor(0.8)

      Spacer(minLength: 0)

      Text(value)
        .font(sizeCategory.isAccessibilityCategory ? .brand(.title3, weight: .bold) : .brand(.title2, weight: .bold))
        .foregroundStyle(valueColor)
        .lineLimit(1)
        .minimumScaleFactor(0.6)

      sub()
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .padding(12)
    .background(highlighted ? Color.errorBackground : Color(uiColor: .systemGray6))
    .overlay(
      RoundedRectangle(cornerRadius: 12)
        .stroke(highlighted ? Color.errorBorder : Color.clear, lineWidth: 1)
    )
    .clipShape(RoundedRectangle(cornerRadius: 12))
    .accessibilityElement(children: .combine)
  }
}

#Preview {
  VStack {
    CoachStatsGrid(insights: CoachInsights(
      daysSinceContact: 64, isOverdue: true, totalInteractions: 2,
      sent: 1, received: 1, responseRate: 100, mostUsedChannel: .phoneCall))
    CoachStatsGrid(insights: CoachInsights(
      daysSinceContact: 1, isOverdue: false, totalInteractions: 5,
      sent: 4, received: 1, responseRate: 20, mostUsedChannel: .email))
  }
  .padding()
}
