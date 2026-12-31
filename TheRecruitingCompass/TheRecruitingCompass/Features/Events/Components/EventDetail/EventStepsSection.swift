import SwiftUI

/// Where a step gets done. Going there never marks it done.
enum EventStepPlace: Equatable {
  case schools, coaches

  static func of(_ step: EventStep) -> (place: EventStepPlace, label: String)? {
    switch step.key {
    case "plan_schools_and_invites": (.schools, String(localized: "Choose schools and write to coaches"))
    case "send_schedule_and_logistics": (.schools, String(localized: "Message your coaches"))
    case "log_and_follow_up": (.coaches, String(localized: "Go to the coaches you met"))
    default: nil
    }
  }
}

/// The dated steps before and after a camp or showcase. Mirrors web `EventSteps.vue`.
struct EventStepsSection: View {
  let event: FullEvent
  let viewModel: EventStepsViewModel
  let onOpen: (EventStepPlace) -> Void
  @AccessibilityFocusState private var focusedStep: String?

  var body: some View {
    Section {
      Text(viewModel.isParent
        ? "Your athlete checks these off, and you can follow along here."
        : "One thing at a time. If the event date changes, the open steps move with it.")
        .font(.brand(.subheadline))
        .foregroundStyle(.secondary)

      switch viewModel.state {
      case .loading:
        ProgressView().frame(maxWidth: .infinity).accessibilityLabel("Loading the steps")
      case .failed:
        VStack(alignment: .leading, spacing: 4) {
          Text("Couldn't load the steps. Check your connection and try again.")
            .font(.brand(.subheadline))
            .foregroundStyle(Color.errorRed)
          Button("Try again") { Task { await viewModel.load(event) } }
            .frame(minHeight: 44)
        }
      case .ready:
        ForEach(viewModel.steps(for: event)) { row($0) }
      }
    } header: {
      Text("Before and after this event")
    }
  }

  private func row(_ step: EventStep) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      VStack(alignment: .leading, spacing: 2) {
        Text(verbatim: step.title)
          .font(.brand(.body, weight: .medium))
          .fixedSize(horizontal: false, vertical: true)
        Text(verbatim: dates(step))
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
      }
      .accessibilityElement(children: .combine)
      .accessibilityFocused($focusedStep, equals: step.key)

      if step.isOpen {
        ForEach(step.items, id: \.self) { item in
          HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(verbatim: "\u{2022}").accessibilityHidden(true)
            Text(verbatim: item)
          }
          .font(.brand(.subheadline))
        }
        if let (place, label) = EventStepPlace.of(step) {
          Button { onOpen(place) } label: {
            Text(verbatim: label)
              .font(.brand(.subheadline, weight: .semibold))
              .underline()
              .multilineTextAlignment(.leading)
              .frame(minHeight: 44)
              .contentShape(Rectangle())
          }
          .buttonStyle(.borderless)
          .tint(Color.accentPrimary)
        }
      }

      if viewModel.canChange {
        // Side by side when they fit, stacked at large text sizes.
        ViewThatFits(in: .horizontal) {
          HStack(spacing: 12) { buttons(step) }
          VStack(alignment: .leading, spacing: 8) { buttons(step) }
        }
      }

      if viewModel.failedKey == step.key {
        Text("That change didn't save. Check your connection and try again.")
          .font(.brand(.subheadline))
          .foregroundStyle(Color.errorRed)
      }
    }
    .padding(.vertical, 4)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("eventStep-\(step.key)")
  }

  @ViewBuilder
  private func buttons(_ step: EventStep) -> some View {
    if step.isOpen {
      button("Mark done", label: String(localized: "Mark done: \(step.title)")) {
        await save(step, said: String(localized: "Marked done: \(step.title)")) {
          await viewModel.record(step, as: .completed, for: event)
        }
      }
      .buttonStyle(.borderedProminent)
      .tint(Color.accentFill)
      button("Skip", label: String(localized: "Skip: \(step.title)")) {
        await save(step, said: String(localized: "Skipped: \(step.title)")) {
          await viewModel.record(step, as: .skipped, for: event)
        }
      }
      .buttonStyle(.bordered)
      .foregroundStyle(Color.primary)
    } else if step.canUndo {
      button("Undo", label: String(localized: "Undo: \(step.title)")) {
        await save(step, said: String(localized: "Back on your list: \(step.title)")) {
          await viewModel.undo(step, for: event)
        }
      }
      .buttonStyle(.bordered)
      .foregroundStyle(Color.primary)
    }
  }

  private func button(
    _ title: LocalizedStringKey, label: String, action: @escaping () async -> Void
  ) -> some View {
    Button { Task { await action() } } label: {
      Text(title).font(.brand(.subheadline, weight: .semibold)).frame(minHeight: 32)
    }
    .disabled(viewModel.isSaving)
    .accessibilityLabel(label)
  }

  /// The button that was pressed may be gone afterwards, so VoiceOver goes back to the step.
  private func save(_ step: EventStep, said announcement: String, change: () async -> Bool) async {
    let isSaved = await change()
    focusedStep = step.key
    if isSaved {
      AccessibilityNotification.Announcement(announcement).post()
    } else if viewModel.failedKey == step.key {
      AccessibilityNotification.Announcement(
        String(localized: "That change didn't save. Check your connection and try again.")).post()
    }
  }

  private func dates(_ step: EventStep) -> String {
    let due = DateFormatting.isoDateString(step.dueOn)
    switch step.status {
    case .completed: return String(localized: "Done. It was due \(due)")
    case .skipped: return String(localized: "Skipped. It was due \(due)")
    case .unknown: return String(localized: "It was due \(due)")
    case nil:
      let when = step.isOverdue ? String(localized: "Was due \(due)") : String(localized: "Due \(due)")
      guard let sendBy = step.sendBy else { return when }
      return when + " \u{2022} " + String(localized: "Send by \(DateFormatting.isoDateString(sendBy))")
    }
  }
}
