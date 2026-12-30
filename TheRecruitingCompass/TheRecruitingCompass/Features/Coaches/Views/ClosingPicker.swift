import SwiftUI

/// How the intro ends: a call, an invitation, a request for information or a question.
/// Mirrors web `ClosingPicker.vue`.
struct ClosingPicker: View {
  let goals: MessageGoalsViewModel

  private var choices: MessageGoalsViewModel.Choices { goals.choices }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("How do you want to end it?")
        .font(.brand(.subheadline, weight: .medium))
        .accessibilityAddTraits(.isHeader)
      if goals.mayNotReplyYet {
        Text("You can still email this coach. Depending on NCAA rules, they may not be able to reply yet.")
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
          .accessibilityIdentifier("closingContactNote")
      }
      ForEach(AssembledMessage.IntroAsk.allCases, id: \.self) { ask in
        MessageOptionRow(label: ask.label, isOn: goals.closing == ask) { goals.choose { $0.ask = ask } }
      }
      switch goals.closing {
      case .call: callTimes
      case .event: eventPicker
      case .info, .fit: EmptyView()
      }
    }
  }

  // MARK: - Call

  @ViewBuilder
  private var callTimes: some View {
    ForEach(choices.calls.indices, id: \.self) { index in
      CallWindowEditor(
        title: index == 0 ? "First time" : "Second time",
        window: Binding(
          get: { choices.calls[index] }, set: { window in goals.choose { $0.calls[index] = window } }))
    }
    Text("Time zone")
      .font(.brand(.subheadline, weight: .medium))
      .accessibilityHidden(true)
    Picker("Time zone", selection: Binding(
      get: { choices.timeZone }, set: { zone in goals.choose { $0.timeZone = zone } })) {
      Text("Choose a time zone").tag("")
      ForEach(CallTimeZone.allCases, id: \.rawValue) { Text($0.label).tag($0.rawValue) }
    }
    .pickerStyle(.menu)
    .frame(minHeight: 44)
    .accessibilityIdentifier("closingTimeZone")
    if let hint = callHint {
      Text(hint)
        .font(.brand(.caption))
        .foregroundStyle(.secondary)
        .accessibilityIdentifier("closingCallHint")
    }
  }

  private var callHint: LocalizedStringKey? {
    let ready = choices.calls.compactMap(\.text).count
    if ready > 0, choices.timeZone.isEmpty { return "Choose a time zone to add your times to the message." }
    return ready < choices.calls.count ? "Give two times so the coach can pick one." : nil
  }

  // MARK: - Event

  @ViewBuilder
  private var eventPicker: some View {
    Text("Which event?")
      .font(.brand(.subheadline, weight: .medium))
      .accessibilityHidden(true)
    Picker("Which event?", selection: Binding(
      get: { choices.event }, set: { event in goals.choose { $0.event = event } })) {
      ForEach(goals.introEvents, id: \.id) { event in
        Text([event.name, TemplateComputed.eventDates(event)].compactMap { $0 }.joined(separator: " · "))
          .tag(event.id.map(MessageGoalsViewModel.EventChoice.saved))
      }
      Text("An event I haven't saved").tag(MessageGoalsViewModel.EventChoice?.some(.unsaved))
    }
    .pickerStyle(.menu)
    .frame(minHeight: 44)
    .accessibilityIdentifier("closingEvent")
    if goals.composer.eventsFailed {
      Text("Couldn't load your events. You can still type the details.")
        .font(.brand(.caption))
        .foregroundStyle(.secondary)
    }
  }
}

private extension AssembledMessage.IntroAsk {
  var label: LocalizedStringKey {
    switch self {
    case .call: return "Ask for a call"
    case .event: return "Invite them to see me play"
    case .info: return "Ask for the questionnaire or camp dates"
    case .fit: return "Ask what they look for at my position"
    }
  }
}

/// A day and a stretch of time. Empty until the athlete adds one: a date picker always shows a
/// date, and it shouldn't offer the coach a time nobody chose.
private struct CallWindowEditor: View {
  let title: LocalizedStringKey
  @Binding var window: CallWindow

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text(title)
          .font(.brand(.subheadline, weight: .medium))
        Spacer()
        Button(window.date.isEmpty ? "Add a time" : "Remove") {
          window = window.date.isEmpty ? Self.suggested : CallWindow()
        }
        .frame(minHeight: 44)
        .accessibilityLabel(window.date.isEmpty ? Text("Add a time, \(Text(title))") : Text("Remove, \(Text(title))"))
      }
      if !window.date.isEmpty {
        DatePicker("Date", selection: binding(\.date, Self.day), in: Date()..., displayedComponents: .date)
        DatePicker("From", selection: binding(\.start, Self.time), displayedComponents: .hourAndMinute)
        DatePicker("To", selection: binding(\.end, Self.time), displayedComponents: .hourAndMinute)
        if window.end <= window.start {
          Text("Pick an end time after the start time.")
            .font(.brand(.caption, weight: .medium))
            .foregroundStyle(Color.errorRed)
        }
      }
    }
    .padding(12)
    .background(Color(uiColor: .secondarySystemBackground))
    .clipShape(RoundedRectangle(cornerRadius: 10))
  }

  private func binding(_ field: WritableKeyPath<CallWindow, String>, _ format: DateFormatter) -> Binding<Date> {
    Binding(
      get: { format.date(from: window[keyPath: field]) ?? Date() },
      set: { window[keyPath: field] = format.string(from: $0) })
  }

  private static var suggested: CallWindow {
    let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
    return CallWindow(date: day.string(from: tomorrow), start: "16:00", end: "17:00")
  }

  private static func formatter(_ format: String) -> DateFormatter {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.dateFormat = format
    return formatter
  }
  private static let day = formatter("yyyy-MM-dd")
  private static let time = formatter("HH:mm")
}
