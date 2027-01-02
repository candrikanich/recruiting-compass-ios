import SwiftUI

extension MessageGoal {
  var title: LocalizedStringKey {
    switch self {
    case .intro: return "Introduce myself"
    case .areaCoach: return "Find my area coach"
    case .update: return "Share an update"
    case .invite: return "Invite them to see me play"
    case .thanks: return "Follow up or say thanks"
    case .reply: return "Reply or ask something"
    }
  }

  var hint: LocalizedStringKey {
    switch self {
    case .intro: return "Your first message to this coach"
    case .areaCoach: return "Ask who recruits where you live"
    case .update: return "New results, film, grades or a new position"
    case .invite: return "A showcase, a camp or your schedule"
    case .thanks: return "After an event, a camp, a call or a visit"
    case .reply: return "Answer them, ask for a visit or respond to an offer"
    }
  }

  /// Why this goal is the one suggested.
  var suggestion: LocalizedStringKey {
    switch self {
    case .intro: return "Suggested next step. You haven't logged any contact with this coach yet."
    case .areaCoach: return "Suggested next step. Ask who recruits where you live, so your intro goes to the right coach."
    case .update: return "Suggested next step. Give them something new."
    case .invite: return "Suggested next step. You have an event in the next 2 weeks."
    case .thanks: return "Suggested next step. You talked with this coach in the last 2 days."
    case .reply: return "Suggested next step. They contacted you last."
    }
  }
}

/// First screen of the composer: what the athlete wants to do, the suggested goal first.
struct MessageGoalList: View {
  let goals: MessageGoalsViewModel
  let recipientLine: String
  var periodNote: String?
  let instagramHandle: String?
  let onPick: (MessageGoal) -> Void
  let onWriteOwn: () -> Void
  let onPickSaved: (CommunicationTemplate) -> Void
  let onOpenInstagram: (URL) -> Void

  private var firstName: String { goals.composer.coach.firstName }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        QuickCommRecipientSection(recipientLine: recipientLine)
        if let periodNote { PeriodNoteBanner(text: periodNote) }
        if !goals.isReady {
          ProgressView("Loading your messages…")
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)
        } else if !goals.hasEmail && !goals.hasPhone && !goals.canDirectMessage {
          Text("Add an email or phone number for \(firstName) to message them from here.")
            .font(.brand(.body))
        } else {
          goalSection
          if goals.hasEmail || goals.hasPhone {
            Button("Write my own", action: onWriteOwn)
              .frame(minHeight: 44)
              .accessibilityIdentifier("messageGoalOwn")
          }
          savedSection
        }
        instagramRow
      }
      .font(.brand(.body, weight: .medium))
      .padding()
    }
  }

  @ViewBuilder
  private var goalSection: some View {
    if goals.loadFailed {
      Text("Couldn't load your messages.")
        .font(.brand(.body))
      Button("Try again") { Task { await goals.load() } }
        .frame(minHeight: 44)
        .accessibilityIdentifier("messageGoalsRetry")
    } else {
      Text("What do you want to do?")
        .font(.brand(.headline))
        .accessibilityAddTraits(.isHeader)
      ForEach(goals.goals, id: \.self) { goal in
        row(goal, isSuggested: goal == goals.suggested)
      }
      if !goals.hasEmail {
        Text("Add an email for \(firstName) to see every option.")
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
      }
    }
  }

  private func row(_ goal: MessageGoal, isSuggested: Bool) -> some View {
    Button { onPick(goal) } label: {
      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 4) {
          Text(goal.title)
            .font(.brand(.body, weight: .medium))
            .foregroundStyle(.primary)
          Text(isSuggested ? goal.suggestion : goal.hint)
            .font(.brand(.caption))
            .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.leading)
        Spacer(minLength: 0)
        chevron
      }
      .messageGoalCard(isHighlighted: isSuggested)
    }
    .buttonStyle(.plain)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("messageGoal-\(goal.rawValue)")
  }

  @ViewBuilder
  private var savedSection: some View {
    if !goals.savedTemplates.isEmpty {
      Text("Your saved templates")
        .font(.brand(.headline))
        .accessibilityAddTraits(.isHeader)
      ForEach(goals.savedTemplates) { template in
        Button { onPickSaved(template) } label: {
          Text("\(template.name) · \(template.type == .message ? String(localized: "Text") : String(localized: "Email"))")
            .multilineTextAlignment(.leading)
        }
        .frame(minHeight: 44)
        .accessibilityIdentifier("messageGoalSaved")
      }
    }
  }

  @ViewBuilder
  private var instagramRow: some View {
    if let instagramHandle {
      let handle = instagramHandle.hasPrefix("@") ? String(instagramHandle.dropFirst()) : instagramHandle
      Button {
        if let url = URL(string: "https://instagram.com/\(handle)") { onOpenInstagram(url) }
      } label: {
        HStack(spacing: 12) {
          Image(systemName: "camera.fill")
            .foregroundStyle(Color.accentPrimary)
            .accessibilityHidden(true)
          Text("DM on Instagram")
            .foregroundStyle(.primary)
          Spacer()
          chevron
        }
        .messageGoalCard(isHighlighted: false)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(String(localized: "Open Instagram profile @\(handle)"))
      .accessibilityIdentifier("quickCommChannelInstagram")
    }
  }

  @ViewBuilder
  private var chevron: some View {
    Image(systemName: "chevron.right")
      .font(.brand(.caption, weight: .semibold))
      .foregroundStyle(.tertiary)
      .accessibilityHidden(true)
  }
}

private extension View {
  func messageGoalCard(isHighlighted: Bool) -> some View {
    padding(16)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(isHighlighted ? Color.accentPrimary.opacity(0.08) : Color(uiColor: .secondarySystemBackground))
      .clipShape(RoundedRectangle(cornerRadius: 12))
      .overlay {
        if isHighlighted { RoundedRectangle(cornerRadius: 12).stroke(Color.accentPrimary) }
      }
      .contentShape(Rectangle())
  }
}
