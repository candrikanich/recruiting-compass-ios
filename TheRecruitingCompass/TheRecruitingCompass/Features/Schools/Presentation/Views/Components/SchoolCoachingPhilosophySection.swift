import SwiftUI

struct SchoolCoachingPhilosophySection: View {
  let philosophy: EditableCoachingPhilosophy
  let onEdit: () -> Void

  @State private var isExpanded = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var hasAnyPhilosophy: Bool {
    !philosophy.coachingPhilosophy.isEmpty ||
    !philosophy.coachingStyle.isEmpty ||
    !philosophy.recruitingApproach.isEmpty ||
    !philosophy.communicationStyle.isEmpty ||
    !philosophy.successMetrics.isEmpty
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Label("Coaching Philosophy", systemImage: "quote.bubble")
          .font(.brand(.headline))
          .foregroundStyle(.primary)

        Spacer()

        Button(action: onEdit) {
          Text("Edit")
            .font(.brand(.subheadline))
            .foregroundStyle(Color.accentPrimary)
        }
        .accessibilityLabel(String(localized: "Edit coaching philosophy"))
        .accessibilityHint("Opens form to edit coaching philosophy details")
      }

      if !hasAnyPhilosophy {
        PhilosophyEmptyState()
      } else {
        VStack(spacing: 0) {
          PhilosophyRow(
            label: String(localized: "Coaching Philosophy"),
            value: philosophy.coachingPhilosophy,
            isExpanded: isExpanded
          )

          PhilosophyRow(
            label: String(localized: "Coaching Style"),
            value: philosophy.coachingStyle,
            isExpanded: isExpanded
          )

          PhilosophyRow(
            label: String(localized: "Recruiting Approach"),
            value: philosophy.recruitingApproach,
            isExpanded: isExpanded
          )

          PhilosophyRow(
            label: String(localized: "Communication Style"),
            value: philosophy.communicationStyle,
            isExpanded: isExpanded
          )

          PhilosophyRow(
            label: String(localized: "Success Metrics"),
            value: philosophy.successMetrics,
            isExpanded: isExpanded,
            isLast: true
          )

          Button {
            Motion.withMotion(Motion.expand, reduceMotion: reduceMotion) {
              isExpanded.toggle()
            }
          } label: {
            HStack {
              Text(isExpanded ? String(localized: "Show Less") : String(localized: "Show More"))
                .font(.brand(.subheadline))
                .foregroundStyle(Color.accentPrimary)

              Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                .symbolSwap(on: isExpanded, bounce: false)
                .font(.brand(.caption))
                .foregroundStyle(Color.accentPrimary)
                .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
          }
          .buttonStyle(.plain)
          .accessibilityLabel(isExpanded ? String(localized: "Show less philosophy details") : String(localized: "Show more philosophy details"))
        }
      }
    }
    .padding()
    .background(Color.Surface.card)
    .clipShape(.rect(cornerRadius: 12))
    .brandShadowMd()
  }
}

private struct PhilosophyRow: View {
  let label: String
  let value: String
  let isExpanded: Bool
  var isLast: Bool = false

  private var displayValue: String {
    value.isEmpty ? String(localized: "Not set") : value
  }

  private var valueColor: Color {
    value.isEmpty ? .secondary : .primary
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(label)
        .font(.brand(.subheadline))
        .fontWeight(.medium)
        .foregroundStyle(.secondary)

      Text(displayValue)
        .font(.brand(.body))
        .foregroundStyle(valueColor)
        .lineLimit(isExpanded ? nil : 2)
        .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.vertical, 8)
    .accessibilityElement(children: .combine)
    .accessibilityLabel(String(localized: "\(label): \(displayValue)"))

    if !isLast {
      Divider()
        .accessibilityHidden(true)
    }
  }
}

private struct PhilosophyEmptyState: View {
  var body: some View {
    VStack(spacing: 12) {
      Image(systemName: "quote.bubble")
        .font(.brand(.largeTitle))
        .imageScale(.large)
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)

      Text("No Philosophy Added")
        .font(.brand(.headline))
        .foregroundStyle(.secondary)

      Text("Add coaching philosophy to capture the program's values")
        .font(.brand(.subheadline))
        .foregroundStyle(.tertiary)
        .multilineTextAlignment(.center)
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 32)
    .accessibilityElement(children: .combine)
    .accessibilityLabel(String(localized: "No coaching philosophy added"))
    .accessibilityHint("Use the edit button to add coaching philosophy details")
  }
}

#Preview("With Philosophy") {
  SchoolCoachingPhilosophySection(
    philosophy: EditableCoachingPhilosophy(
      coachingPhilosophy: "Player development first, winning follows",
      coachingStyle: "Positive reinforcement with high accountability",
      recruitingApproach: "Character over talent, team-first mentality",
      communicationStyle: "Open door policy, frequent check-ins",
      successMetrics: "Player growth, team culture, on-field results"
    ),
    onEdit: {}
  )
  .padding()
}

#Preview("Empty") {
  SchoolCoachingPhilosophySection(
    philosophy: EditableCoachingPhilosophy(),
    onEdit: {}
  )
  .padding()
}
