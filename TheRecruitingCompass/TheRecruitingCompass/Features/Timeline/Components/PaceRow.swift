import SwiftUI

/// How the athlete is doing, in words, always with the one action that would help most (web `PaceStatus.vue`).
struct PaceRow: View {
  struct Pace: Equatable {
    let label: String
    let color: Color
    let action: PaceAction

    /// `nil` for a label this version doesn't know: show nothing, never the raw value.
    init?(_ status: StatusScore) {
      guard let label = status.label.displayText else { return nil }
      self.label = label
      color = status.color
      action = PaceAction(for: status.breakdown)
    }
  }

  let pace: Pace
  let onAction: () -> Void

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    if dynamicTypeSize.isAccessibilitySize {
      stacked
    } else {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 12) {
          label.fixedSize()
          action.fixedSize()
          Spacer(minLength: 0)
        }
        stacked
      }
    }
  }

  @ViewBuilder
  private var stacked: some View {
    VStack(alignment: .leading, spacing: 0) {
      label
      action
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  @ViewBuilder
  private var label: some View {
    HStack(spacing: 6) {
      Circle()
        .fill(pace.color)
        .frame(width: 10, height: 10)
        .accessibilityHidden(true)
      Text(pace.label)
        .font(.brand(.subheadline, weight: .semibold))
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(String(localized: "Pace: \(pace.label)"))
    .accessibilityIdentifier("pace-label")
  }

  @ViewBuilder
  private var action: some View {
    Button(action: onAction) {
      Text(pace.action.text)
        .font(.brand(.subheadline, weight: .medium))
        .foregroundStyle(Color.accentPrimary)
        .underline()
        .multilineTextAlignment(.leading)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("pace-action")
  }
}
