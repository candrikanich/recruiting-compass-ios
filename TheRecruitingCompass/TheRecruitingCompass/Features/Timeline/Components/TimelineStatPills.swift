import SwiftUI

struct TimelineStatPills: View {
  let taskCompleted: Int
  let taskTotal: Int
  let milestonesCompleted: Int
  let milestonesTotal: Int

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  private var taskPercent: Int {
    guard taskTotal > 0 else { return 0 }
    return Int(round(Double(taskCompleted) / Double(taskTotal) * 100))
  }

  /// What a card prints and speaks; pinned by `TimelineStatPillsTests`.
  struct CardText: Equatable {
    let value: String
    let accessibility: String
  }

  enum Card: Hashable, CaseIterable {
    case tasks, milestones
  }

  func cardText(for card: Card) -> CardText {
    switch card {
    case .tasks:
      CardText(
        value: "\(taskCompleted)/\(taskTotal)",
        accessibility: String(localized: "Tasks \(taskCompleted) of \(taskTotal) complete, \(taskPercent) percent")
      )
    case .milestones:
      CardText(
        value: "\(milestonesCompleted)/\(milestonesTotal)",
        accessibility: String(localized: "Milestones \(milestonesCompleted) of \(milestonesTotal) complete")
      )
    }
  }

  @ViewBuilder
  private var cards: some View {
    ForEach(Card.allCases, id: \.self) { card in
      switch card {
      case .tasks: tasksCard
      case .milestones: milestonesCard
      }
    }
  }

  /// Side by side while every title and value fits its card on one line. Failing that, titles drop two Dynamic Type
  /// steps (still scaling with the user's setting); failing that, the cards stack as they do at accessibility sizes.
  var body: some View {
    if dynamicTypeSize.isAccessibilitySize {
      VStack(spacing: 12) { cards }
    } else {
      ViewThatFits(in: .horizontal) {
        EqualColumns(spacing: 12) { cards }
        EqualColumns(spacing: 12) { cards }.environment(\.statCardTitleSteps, 2)
        VStack(spacing: 12) { cards }
      }
    }
  }

  @ViewBuilder
  private var tasksCard: some View {
    statCard(
      icon: "checklist",
      label: String(localized: "Tasks"),
      text: cardText(for: .tasks),
      accent: Color.accentPrimary,
      progress: Double(taskCompleted),
      total: Double(taskTotal)
    )
  }

  @ViewBuilder
  private var milestonesCard: some View {
    statCard(
      icon: "flag.checkered",
      label: String(localized: "Milestones"),
      text: cardText(for: .milestones),
      accent: Color.amberGold,
      progress: Double(milestonesCompleted),
      total: Double(milestonesTotal)
    )
  }

  private func statCard(
    icon: String,
    label: String,
    text: CardText,
    accent: Color,
    progress: Double,
    total: Double
  ) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      StatCardTitle(icon: icon, label: label, accent: accent)

      Text(text.value)
        .font(.brand(.title3, weight: .bold))
        .monospacedDigit()
        .foregroundStyle(.primary)
        .contentTransition(.numericText())

      ProgressView(value: min(progress, total), total: max(1, total))
        .tint(accent)
        .scaleEffect(x: 1, y: 0.8, anchor: .center)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .padding(12)
    .background(Color(.secondarySystemBackground))
    .clipShape(RoundedRectangle(cornerRadius: 12))
    .accessibilityElement(children: .combine)
    .accessibilityLabel(text.accessibility)
  }
}

#Preview {
  TimelineStatPills(
    taskCompleted: 14,
    taskTotal: 28,
    milestonesCompleted: 3,
    milestonesTotal: 4
  )
  .padding()
}

/// Icon and label on one line. Squeezed rows drop its Dynamic Type size a couple of steps (via the environment)
/// rather than truncating or breaking the word.
private struct StatCardTitle: View {
  let icon: String
  let label: String
  let accent: Color

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.statCardTitleSteps) private var steps

  var body: some View {
    HStack(spacing: 5) {
      Image(systemName: icon)
        .font(.brand(.caption))
        .foregroundStyle(accent)
      Text(label)
        .font(.brand(.caption))
        .foregroundStyle(.secondary)
    }
    .environment(\.dynamicTypeSize, dynamicTypeSize.steppedDown(by: steps))
  }
}

private extension EnvironmentValues {
  @Entry var statCardTitleSteps = 0
}

private extension DynamicTypeSize {
  func steppedDown(by steps: Int) -> DynamicTypeSize {
    let all = DynamicTypeSize.allCases
    guard let index = all.firstIndex(of: self) else { return self }
    return all[max(0, index - steps)]
  }
}

/// Equal-width columns whose ideal width is `count` times the widest child's ideal width, so `ViewThatFits`
/// can tell when the cards no longer fit side by side.
private struct EqualColumns: Layout {
  let spacing: CGFloat

  private func columnWidth(_ proposal: ProposedViewSize, _ subviews: Subviews) -> CGFloat {
    let gaps = spacing * CGFloat(max(0, subviews.count - 1))
    if let width = proposal.width { return (width - gaps) / CGFloat(max(1, subviews.count)) }
    return subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let column = columnWidth(proposal, subviews)
    let gaps = spacing * CGFloat(max(0, subviews.count - 1))
    let height = subviews.map { $0.sizeThatFits(ProposedViewSize(width: column, height: nil)).height }.max() ?? 0
    return CGSize(width: proposal.width ?? column * CGFloat(subviews.count) + gaps, height: height)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let column = columnWidth(ProposedViewSize(width: bounds.width, height: nil), subviews)
    for (index, subview) in subviews.enumerated() {
      subview.place(
        at: CGPoint(x: bounds.minX + CGFloat(index) * (column + spacing), y: bounds.minY),
        proposal: ProposedViewSize(width: column, height: bounds.height))
    }
  }
}
