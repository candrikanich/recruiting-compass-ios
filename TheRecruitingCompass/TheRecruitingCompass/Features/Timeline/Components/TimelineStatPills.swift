import SwiftUI

struct TimelineStatPills: View {
  /// `nil` until the family has a coach and a conversation; a new account would otherwise read "at risk".
  let status: Status?
  let taskCompleted: Int
  let taskTotal: Int
  let milestonesCompleted: Int
  let milestonesTotal: Int

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  struct Status: Equatable {
    let score: Int
    let label: StatusLabel?
  }

  enum Card: Hashable {
    case status, tasks, milestones
  }

  /// The cards on screen, in order. The status card exists only when there is a status to show.
  var visibleCards: [Card] {
    (status == nil ? [] : [.status]) + [.tasks, .milestones]
  }

  private var taskPercent: Int {
    guard taskTotal > 0 else { return 0 }
    return Int(round(Double(taskCompleted) / Double(taskTotal) * 100))
  }

  /// What a card prints and speaks. `TimelineStatPillsTests` pins these values; `TimelineStatPillsRenderingTests`
  /// renders the view to prove `statCard` paints the caption.
  struct CardText: Equatable {
    let value: String
    let caption: String?
    let accessibility: String
  }

  var statusText: String? { status?.label?.displayText }

  var statusAccessibility: String {
    let score = status?.score ?? 0
    let base = String(localized: "Status score \(score) out of 100")
    guard let statusText else { return base }
    return "\(base), \(statusText)"
  }

  func cardText(for card: Card) -> CardText {
    switch card {
    case .status:
      CardText(value: "\(status?.score ?? 0)/100", caption: statusText, accessibility: statusAccessibility)
    case .tasks:
      CardText(
        value: "\(taskCompleted)/\(taskTotal)",
        caption: nil,
        accessibility: String(localized: "Tasks \(taskCompleted) of \(taskTotal) complete, \(taskPercent) percent")
      )
    case .milestones:
      CardText(
        value: "\(milestonesCompleted)/\(milestonesTotal)",
        caption: nil,
        accessibility: String(localized: "Milestones \(milestonesCompleted) of \(milestonesTotal) complete")
      )
    }
  }

  private var statusColor: Color {
    guard let label = status?.label else { return .secondary }
    switch label {
    case .gettingStarted: return .secondary
    case .onTrack: return .successGreen
    case .slightlyBehind: return Color(hex: "F59E0B")
    case .atRisk: return .errorRed
    case .unknown: return .secondary
    }
  }

  var body: some View {
    let layout = dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(spacing: 12))
      : AnyLayout(HStackLayout(spacing: 12))
    layout {
      ForEach(visibleCards, id: \.self) { card in
        switch card {
        case .status: statusCard
        case .tasks: tasksCard
        case .milestones: milestonesCard
        }
      }
    }
  }

  @ViewBuilder
  private var statusCard: some View {
    let statusScore = status?.score ?? 0
    statCard(
      icon: "gauge.with.dots.needle.bottom.50percent",
      label: String(localized: "Status"),
      text: cardText(for: .status),
      accent: statusColor,
      progress: Double(statusScore),
      total: 100
    )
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
      HStack(spacing: 5) {
        Image(systemName: icon)
          .font(.brand(.caption))
          .foregroundStyle(accent)
        // Shrinking the glyphs also shrinks the line, which would lift this card's bar above its neighbours';
        // the hidden unscaled copy keeps the row height the same on every card.
        Text(label)
          .font(.brand(.caption))
          .lineLimit(1)
          .hidden()
          .overlay(alignment: .leading) {
            Text(label)
              .font(.brand(.caption))
              .foregroundStyle(.secondary)
              .lineLimit(1)
              .minimumScaleFactor(0.6)
          }
      }

      Text(text.value)
        .font(.brand(.title3, weight: .bold))
        .foregroundStyle(.primary)
        .contentTransition(.numericText())

      if let caption = text.caption {
        Text(caption)
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
      }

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
    status: .init(score: 72, label: .onTrack),
    taskCompleted: 14,
    taskTotal: 28,
    milestonesCompleted: 3,
    milestonesTotal: 4
  )
  .padding()
}
