import SwiftUI
import WidgetKit

struct NextUpWidgetView: View {
  let state: NextUpWidgetState
  @Environment(\.widgetFamily) private var family

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      NextUpWidgetHeader(heading: state.heading, namesAthlete: state.namesAthlete)
      switch state {
      case .step(let step, let then, _):
        if family == .systemMedium {
          MediumStep(step: step, then: then)
        } else {
          SmallStep(step: step)
        }
      case .caughtUp, .signedOut, .needsRefresh:
        if let message = state.message {
          Message(title: message.title, detail: message.detail, isDone: state.isCaughtUp)
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    // Past this the step itself no longer fits, and it is the one thing the widget is for.
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
  }
}

private struct NextUpWidgetHeader: View {
  let heading: String
  let namesAthlete: Bool

  var body: some View {
    HStack(spacing: 6) {
      Text(heading)
        .font(.brand(.footnote, weight: .semibold))
        .foregroundStyle(Color.accentPrimary)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .widgetAccentable()
        .privacySensitive(namesAthlete)
      Spacer(minLength: 0)
      Image(.appLogo)
        .resizable()
        .widgetAccentedRenderingMode(.desaturated)
        .scaledToFit()
        .frame(width: 20, height: 20)
        .accessibilityHidden(true)
    }
  }
}

private struct SmallStep: View {
  let step: WidgetSnapshot.Step

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Spacer(minLength: 0)
      StepTitle(text: step.title, lines: step.schoolName == nil ? 4 : 3).privacySensitive()
      Spacer(minLength: 0)
      if let school = step.schoolName {
        Detail(text: school).privacySensitive()
      }
    }
    .accessibilityElement(children: .combine)
    .accessibilityValue(step.action)
  }
}

private struct MediumStep: View {
  let step: WidgetSnapshot.Step
  let then: String?

  /// The dashboard's reason, or the school when a suggestion has none.
  private var reason: String? { step.why ?? step.schoolName }

  var body: some View {
    // Larger text drops the least useful lines first. The whole widget opens the step, with or without its button.
    ViewThatFits(in: .vertical) {
      content(titleLines: 2, showsReason: true, showsButton: true)
      content(titleLines: 2, showsReason: false, showsButton: true)
      content(titleLines: 3, showsReason: false, showsButton: false)
    }
  }

  private func content(titleLines: Int, showsReason: Bool, showsButton: Bool) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Spacer(minLength: 0)
      VStack(alignment: .leading, spacing: 2) {
        StepTitle(text: step.title, lines: titleLines).privacySensitive()
        if showsReason, let reason { Detail(text: reason).privacySensitive() }
      }
      .accessibilityElement(children: .combine)
      .accessibilityValue(showsButton ? "" : step.action)
      Spacer(minLength: 0)
      if showsButton {
        HStack(spacing: 12) {
          Link(destination: step.link) { ActionLabel(text: step.action) }
          Spacer(minLength: 0)
          if let then {
            Detail(text: String(localized: "Then: \(then)"))
              .multilineTextAlignment(.trailing)
              .privacySensitive()
          }
        }
      }
    }
  }
}

private struct Message: View {
  let title: String
  let detail: String
  let isDone: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Spacer(minLength: 0)
      StepTitle(text: title, lines: 3)
      Spacer(minLength: 0)
      HStack(spacing: 6) {
        Image(systemName: isDone ? "checkmark.circle" : "arrow.up.forward.app")
          .font(.footnote)
          .foregroundStyle(isDone ? Color.accentPrimary : Color.Text.muted)
          .accessibilityHidden(true)
        Detail(text: detail).minimumScaleFactor(0.8)
      }
    }
    .accessibilityElement(children: .combine)
  }
}

private struct StepTitle: View {
  let text: String
  let lines: Int

  var body: some View {
    Text(text)
      .font(.brand(.title3, weight: .semibold))
      .foregroundStyle(Color.Text.primary)
      .lineLimit(lines)
      .minimumScaleFactor(0.75)
  }
}

private struct Detail: View {
  let text: String

  var body: some View {
    Text(text)
      .font(.brand(.caption))
      .foregroundStyle(Color.Text.muted)
      .lineLimit(1)
  }
}

private struct ActionLabel: View {
  let text: String
  @Environment(\.widgetRenderingMode) private var renderingMode

  var body: some View {
    Text(text)
      .font(.brand(.footnote, weight: .semibold))
      .foregroundStyle(.white)
      .lineLimit(1)
      // iOS can tint the full-color drawing until it reloads the widget; its own tint group keeps the label apart.
      .widgetAccentable()
      .padding(.horizontal, 14)
      .frame(minHeight: 30)
      // Tinted modes paint everything one color, so a solid fill would hide its own label.
      .background(
        renderingMode == .fullColor ? Color.accentFill : Color.white.opacity(0.2), in: .rect(cornerRadius: 8))
  }
}

extension NextUpWidgetState {
  fileprivate var namesAthlete: Bool {
    switch self {
    case .step(_, _, .parent(.some)), .caughtUp(.parent(.some)): true
    default: false
    }
  }

  fileprivate var isCaughtUp: Bool {
    if case .caughtUp = self { return true }
    return false
  }
}
