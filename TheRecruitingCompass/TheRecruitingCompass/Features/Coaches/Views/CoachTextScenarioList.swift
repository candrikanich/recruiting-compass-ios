import SwiftUI

/// "What did they say?": the first question when answering a coach's text.
struct CoachTextScenarioList: View {
  let coachName: String
  let onPick: (CoachTextReplyViewModel.Said) -> Void

  var body: some View {
    Text("What did \(coachName) say?")
      .font(.brand(.headline))
      .accessibilityAddTraits(.isHeader)
    ForEach(CoachTextReplyViewModel.Said.allCases, id: \.self, content: scenarioRow)
    Text("Picking one adds their text to your history with \(coachName).")
      .font(.brand(.caption))
      .foregroundStyle(.secondary)
  }

  private func scenarioRow(_ said: CoachTextReplyViewModel.Said) -> some View {
    Button {
      onPick(said)
    } label: {
      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 4) {
          Text(said.title)
            .font(.brand(.body, weight: .medium))
            .foregroundStyle(.primary)
          Text(said.hint)
            .font(.brand(.caption))
            .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.leading)
        Spacer(minLength: 0)
        Image(systemName: "chevron.right")
          .font(.brand(.caption, weight: .semibold))
          .foregroundStyle(.tertiary)
          .accessibilityHidden(true)
      }
      .padding(16)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Color(uiColor: .secondarySystemBackground))
      .clipShape(RoundedRectangle(cornerRadius: 12))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("coachTextSaid-\(said.rawValue)")
  }
}

extension CoachTextReplyViewModel.Said {
  var title: LocalizedStringKey {
    switch self {
    case .interest: return "They're interested"
    case .question: return "They asked a question"
    case .call: return "They want to talk"
    case .invite: return "They invited me"
    }
  }

  var hint: LocalizedStringKey {
    switch self {
    case .interest: return "They said hi, or that they like what they've seen"
    case .question: return "About your schedule, grades, plans or anything else"
    case .call: return "They suggested a time for a call"
    case .invite: return "To a camp or an event. An invite isn't an offer."
    }
  }
}
