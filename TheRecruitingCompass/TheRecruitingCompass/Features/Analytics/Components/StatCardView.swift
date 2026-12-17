import SwiftUI

struct StatCardView: View {
  let card: SummaryCard

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Image(systemName: card.iconName)
          .font(.brand(.title3))
          .foregroundStyle(card.color)
          .accessibilityHidden(true)

        Spacer()

        if let trend = card.trend {
          trendBadge(trend)
        }
      }

      Text("\(card.value)")
        .font(.brand(.title, weight: .bold))
        .monospacedDigit()
        .foregroundStyle(Color.darkSlate)

      Text(card.title)
        .font(.brand(.caption))
        .foregroundStyle(Color.secondaryText)
    }
    .padding()
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.Surface.card)
    .clipShape(RoundedRectangle(cornerRadius: 12))
    .brandShadowSm()
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(accessibilityLabelText)
    .accessibilityValue(card.trend ?? "")
  }

  private var accessibilityLabelText: String {
    var label = "\(card.title): \(card.value)"
    if let trend = card.trend {
      let direction = card.isPositiveTrend ? "up" : card.isNegativeTrend ? "down" : ""
      if !direction.isEmpty {
        label += ", trending \(direction), \(trend)"
      } else {
        label += ", \(trend)"
      }
    }
    return String(localized: "\(label)")
  }

  @ViewBuilder
  private func trendBadge(_ trend: String) -> some View {
    let isPositive = card.isPositiveTrend
    let isNegative = card.isNegativeTrend

    HStack(spacing: 2) {
      if isPositive {
        Image(systemName: "arrow.up.right")
          .font(.brand(.caption))
      } else if isNegative {
        Image(systemName: "arrow.down.right")
          .font(.brand(.caption))
      }
      Text(trend)
        .font(.brand(.caption))
    }
    .foregroundStyle(isPositive ? Color.successGreen : isNegative ? Color.errorRed : Color.secondaryText)
  }
}
