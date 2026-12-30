import SwiftUI

// The fields and sections of the message composer, one per question or step.

struct QuickCommRecipientSection: View {
  let recipientLine: String

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(recipientLine)
        .font(.brand(.subheadline))
        .foregroundStyle(.primary)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(12)
    .background(Color(uiColor: .tertiarySystemFill))
    .clipShape(RoundedRectangle(cornerRadius: 10))
    .accessibilityElement(children: .combine)
    .accessibilityLabel(String(localized: "Recipient: \(recipientLine)"))
  }
}

/// One labeled text answer on the "Complete your info" step. Multi-line (why-program /
/// why-fit) by default; `singleLine` for short values like intended major.
struct QuickCommSpecificityField: View {
  let title: String
  let prompt: String
  @Binding var text: String
  let disabled: Bool
  var singleLine: Bool = false
  var isRequired: Bool = false
  /// Shown while the editor holds unedited starter text — generic copy coaches delete on sight.
  var flag: String?
  let fieldId: String
  let focusedField: FocusState<String?>.Binding

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title)
        .font(.brand(.subheadline, weight: .medium))
      Group {
        if singleLine {
          TextField(prompt, text: $text)
        } else {
          TextField(prompt, text: $text, axis: .vertical)
            .lineLimit(3...6)
        }
      }
      .focused(focusedField, equals: fieldId)
      .textFieldStyle(.roundedBorder)
      .disabled(disabled)
      if let flag {
        Label(flag, systemImage: "exclamationmark.triangle.fill")
          .font(.brand(.caption, weight: .medium))
          .foregroundStyle(Color.warningOrange)
          .accessibilityIdentifier("quickCommPersonalizeFlag")
      }
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel([title, isRequired ? String(localized: "Required") : nil, flag]
      .compactMap { $0 }.joined(separator: ". "))
  }
}

/// Boolean "did you complete the questionnaire?" row on the unified step. Replaces the old
/// yes/no pre-send alert; the toggle drives `commitMissingInfo` (persist on true).
struct QuickCommQuestionnaireField: View {
  let title: String
  let prompt: String
  @Binding var completed: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title)
        .font(.brand(.subheadline, weight: .medium))
      Toggle(isOn: $completed) {
        Text(prompt)
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
      }
    }
    .accessibilityIdentifier("quickCommQuestionnaireToggle")
  }
}

/// Editable subject line for email templates (reads effective, writes the VM override).
struct QuickCommSubjectField: View {
  @Binding var subject: String

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("Subject")
        .font(.brand(.caption))
        .foregroundStyle(.secondary)
      TextField(String(localized: "Subject"), text: $subject)
        .textFieldStyle(.roundedBorder)
        .font(.brand(.subheadline))
    }
    .accessibilityIdentifier("quickCommSubjectField")
  }
}

/// Nudge shown when the template wants stats but the athlete has none yet — opens the
/// metrics editor so a number can be added before sending.
struct QuickCommAddMetricCTA: View {
  let onTap: () -> Void

  var body: some View {
    Button(action: onTap) {
      HStack(spacing: 12) {
        Image(systemName: "chart.bar.fill")
          .foregroundStyle(Color.accentPrimary)
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          Text("Add a metric to strengthen this email")
            .font(.brand(.subheadline, weight: .medium))
            .foregroundStyle(.primary)
          Text("Coaches look for numbers — your key performance metrics, etc.")
            .font(.brand(.caption))
            .foregroundStyle(.secondary)
        }
        Spacer()
        Image(systemName: "chevron.right")
          .font(.brand(.caption, weight: .semibold))
          .foregroundStyle(.tertiary)
          .accessibilityHidden(true)
      }
      .padding(12)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Color.accentPrimary.opacity(0.08))
      .clipShape(RoundedRectangle(cornerRadius: 10))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("quickCommAddMetricCTA")
    .accessibilityHint("Opens the metrics editor")
  }
}

/// Editable message area (Step 2) plus, when the channel has a limit, a counter that turns red
/// when over it. The rendered preview lives on its own screen (Step 3).
struct QuickCommBodyEditor: View {
  @Binding var text: String
  let characterCount: Int
  /// Nil for email, which has none.
  let limit: Int?
  let overLimit: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("Message")
        .font(.brand(.caption))
        .foregroundStyle(.secondary)
      TextEditor(text: $text)
        .font(.brand(.caption))
        .frame(minHeight: 160)
        .padding(4)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(uiColor: .separator)))
        .accessibilityIdentifier("quickCommBodyEditor")
      if let limit {
        Text("\(characterCount)/\(limit)")
          .font(.brand(.caption2).monospacedDigit())
          .foregroundStyle(overLimit ? Color.errorRed : Color.secondary)
          .frame(maxWidth: .infinity, alignment: .trailing)
          .accessibilityLabel(String(localized: "\(characterCount) of \(limit) characters"))
      }
    }
  }
}

/// Amber-highlighted, read-only render of the effective body — what the coach will see (Step 3).
struct QuickCommBodyPreview: View {
  /// Nil for a text, which has no subject.
  let subject: String?
  let preview: AttributedString
  let plainBody: String

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("Preview — what the coach sees")
        .font(.brand(.caption))
        .foregroundStyle(.secondary)
      if let subject, !subject.isEmpty {
        Text(subject)
          .font(.brand(.subheadline, weight: .semibold))
          .accessibilityLabel(String(localized: "Subject: \(subject)"))
          .accessibilityIdentifier("quickCommPreviewSubject")
      }
      Text(preview)
        .font(.brand(.caption))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(Color(uiColor: .tertiarySystemFill))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityLabel(String(localized: "Message preview: \(plainBody)"))
    }
  }
}

struct QuickCommActionsSection: View {
  let channel: QuickCommunicationViewModel.SendChannel
  let coachEmail: String
  let sendDisabled: Bool
  let onSendEmail: () -> Void
  let onSendText: () -> Void
  let onSendDirectMessage: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      // Email/text sends respect the token/guardrail gate.
      Group {
        switch channel {
        case .email:
          Button(action: onSendEmail) {
            Label("Send email", systemImage: "envelope.fill")
              .font(.brand(.body, weight: .medium))
              .frame(maxWidth: .infinity)
              .padding(.vertical, 12)
          }
          .buttonStyle(.borderedProminent)
          .accessibilityLabel(String(localized: "Send email to \(coachEmail)"))
          .accessibilityHint("Opens Mail to compose; the message is logged only when sent")
        case .text:
          Button(action: onSendText) {
            Label("Send text", systemImage: "message.fill")
              .font(.brand(.body, weight: .medium))
              .frame(maxWidth: .infinity)
              .padding(.vertical, 12)
          }
          .buttonStyle(.borderedProminent)
          .accessibilityLabel(String(localized: "Send text to coach"))
          .accessibilityHint("Opens Messages to compose; the message is logged only when sent")
        case .dm:
          Text("Your message is copied for you. Paste it in Instagram.")
            .font(.brand(.caption))
            .foregroundStyle(.secondary)
          Button(action: onSendDirectMessage) {
            Label("Copy and open Instagram", systemImage: "doc.on.doc.fill")
              .font(.brand(.body, weight: .medium))
              .frame(maxWidth: .infinity)
              .padding(.vertical, 12)
          }
          .buttonStyle(.borderedProminent)
          .accessibilityIdentifier("quickCommSendDirectMessage")
        }
      }
      .disabled(sendDisabled)
      .opacity(sendDisabled ? 0.5 : 1)
    }
  }
}
