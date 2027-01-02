import SwiftUI

/// A goal's own questions: which wording or template the message uses.
/// Mirrors web `MessageGoalForm.vue`.
struct MessageGoalForm: View {
  let goals: MessageGoalsViewModel

  private var choices: MessageGoalsViewModel.Choices { goals.choices }

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      if case .goal(let goal) = goals.start {
        MessageChannelPicker(goals: goals)
        if let notice = goals.noTextNotice {
          Text(notice)
            .font(.brand(.subheadline))
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("messageGoalNoText")
        }
        switch goal {
        case .intro where goals.composer.channel == .dm:
          EmptyView()
        case .intro:
          YesNoQuestion("Did someone refer you to this coach?", answer: choices.referred) { answer in
            goals.choose { $0.referred = answer }
          }
          if goals.hasRosterNeed {
            YesNoQuestion("Do they need someone at your position?", answer: choices.rosterNeed) { answer in
              goals.choose { $0.rosterNeed = answer }
            }
          }
          SubjectBuilder(goals: goals)
          ClosingPicker(goals: goals)
        case .areaCoach: areaCoachQuestions
        case .update: updateQuestions
        case .invite: inviteQuestions
        case .thanks:
          question("What just happened?") {
            ForEach(goals.thanksKinds, id: \.self) { kind in
              option(kind.label, isOn: choices.thanks == kind) { goals.choose { $0.thanks = kind } }
            }
          }
        case .reply:
          question("What do you want to do?") {
            ForEach(ReplyKind.allCases, id: \.self) { kind in
              option(kind.label, isOn: choices.reply == kind) { goals.choose { $0.reply = kind } }
            }
          }
        }
      }
    }
  }

  @ViewBuilder
  private var areaCoachQuestions: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("Check the staff page first. If it lists who recruits your area, save that coach on the school's page and skip this email.")
        .font(.brand(.subheadline))
      if let link = StaffPageLink(school: goals.composer.school) {
        Link(link.title, destination: link.url)
          .font(.brand(.subheadline, weight: .medium))
          .frame(minHeight: 44)
          .accessibilityIdentifier("messageGoalStaffPage")
      }
    }
    question("What do you want to ask?") {
      ForEach(AssembledMessage.AreaCoachQuestion.allCases, id: \.self) { kind in
        option(kind.label, isOn: choices.question == kind) { goals.choose { $0.question = kind } }
          .accessibilityIdentifier("messageGoalQuestion-\(kind.rawValue)")
      }
    }
    option("Add a link to my film", isOn: choices.includeVideo, isMultiple: true) {
      goals.choose { $0.includeVideo.toggle() }
    }
    .accessibilityIdentifier("messageGoalFilm")
  }

  @ViewBuilder
  private var updateQuestions: some View {
    if choices.injury {
      linkButton("Share other news instead") { goals.choose { $0.injury = false } }
        .accessibilityIdentifier("messageGoalOtherNews")
    } else if goals.composer.channel == .text {
      YesNoQuestion("Is this your first text to this coach?", answer: choices.firstText) { answer in
        goals.choose { $0.firstText = answer }
      }
    } else {
      question("What's new?") {
        ForEach(AssembledMessage.UpdateItem.allCases, id: \.self) { item in
          option(item.label, isOn: choices.items.contains(item), isMultiple: true) {
            goals.choose { $0.items.formSymmetricDifference([item]) }
          }
        }
      }
      linkButton("Tell them about an injury") { goals.choose { $0.injury = true } }
        .accessibilityIdentifier("messageGoalInjury")
    }
  }

  @ViewBuilder
  private var inviteQuestions: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text("Which event?")
        .font(.brand(.subheadline, weight: .medium))
        .accessibilityHidden(true)
      Picker("Which event?", selection: Binding(
        get: { choices.event }, set: { event in goals.choose { $0.event = event } })) {
        Text("Choose an event").tag(MessageGoalsViewModel.EventChoice?.none)
        ForEach(goals.invitable, id: \.id) { event in
          Text([event.name, TemplateComputed.eventDates(event)].compactMap { $0 }.joined(separator: " · "))
            .tag(event.id.map(MessageGoalsViewModel.EventChoice.saved))
        }
        if !goals.invitable.isEmpty {
          Text("My whole schedule").tag(MessageGoalsViewModel.EventChoice?.some(.schedule))
        }
        Text("An event I haven't saved").tag(MessageGoalsViewModel.EventChoice?.some(.unsaved))
      }
      .pickerStyle(.menu)
      .frame(minHeight: 44)
      .accessibilityIdentifier("messageGoalEvent")
      if goals.composer.eventsFailed {
        Text("Couldn't load your events. You can still type the details.")
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
      }
    }
    if goals.asksRegistration {
      YesNoQuestion("Have you registered for this camp?", answer: choices.registered) { answer in
        goals.choose { $0.registered = answer }
      }
    }
  }

  private func linkButton(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title)
        .font(.brand(.body, weight: .medium))
        .multilineTextAlignment(.leading)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
  }

  private func question(
    _ title: LocalizedStringKey, @ViewBuilder options: () -> some View) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title)
        .font(.brand(.subheadline, weight: .medium))
        .accessibilityAddTraits(.isHeader)
      options()
    }
  }

  private func option(
    _ label: LocalizedStringKey, isOn: Bool, isMultiple: Bool = false, action: @escaping () -> Void
  ) -> some View {
    MessageOptionRow(label: label, isOn: isOn, isMultiple: isMultiple, action: action)
  }
}

/// One choice in a list: a radio button, or a checkbox when several can be on.
struct MessageOptionRow: View {
  let label: LocalizedStringKey
  let isOn: Bool
  var isMultiple = false
  let action: () -> Void

  private var symbol: String {
    if isMultiple { return isOn ? "checkmark.square.fill" : "square" }
    return isOn ? "largecircle.fill.circle" : "circle"
  }

  var body: some View {
    Button(action: action) {
      HStack(spacing: 12) {
        Image(systemName: symbol)
          .foregroundStyle(isOn ? Color.accentPrimary : Color.secondary)
          .accessibilityHidden(true)
        Text(label)
          .font(.brand(.body))
          .foregroundStyle(.primary)
          .multilineTextAlignment(.leading)
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 8)
      .frame(minHeight: 44)
      .background(isOn ? Color.accentPrimary.opacity(0.08) : Color(uiColor: .secondarySystemBackground))
      .clipShape(RoundedRectangle(cornerRadius: 10))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isOn ? .isSelected : [])
  }
}

/// How to send it, when this message can go out more than one way.
struct MessageChannelPicker: View {
  let goals: MessageGoalsViewModel

  var body: some View {
    if goals.channels.count > 1 {
      VStack(alignment: .leading, spacing: 6) {
        Text("Send as")
          .font(.brand(.subheadline, weight: .medium))
          .accessibilityHidden(true)
        Picker("Send as", selection: Binding(
          get: { goals.composer.channel }, set: { goals.setChannel($0) })) {
          ForEach(goals.channels, id: \.self) { channel in
            Text(channel.label).tag(channel)
          }
        }
        .pickerStyle(.segmented)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Send as")
        .accessibilityIdentifier("messageGoalChannel")
      }
    }
  }
}

private extension MessageGoalsViewModel.Channel {
  var label: LocalizedStringKey {
    switch self {
    case .email: return "Email"
    case .text: return "Text"
    case .dm: return "Instagram"
    }
  }
}

private struct YesNoQuestion: View {
  let title: LocalizedStringKey
  /// Nil until it's answered.
  let answer: Bool?
  let onAnswer: (Bool) -> Void

  init(_ title: LocalizedStringKey, answer: Bool?, onAnswer: @escaping (Bool) -> Void) {
    self.title = title
    self.answer = answer
    self.onAnswer = onAnswer
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title)
        .font(.brand(.subheadline, weight: .medium))
        .accessibilityHidden(true)
      Picker(title, selection: Binding(get: { answer }, set: { if let new = $0 { onAnswer(new) } })) {
        Text("No").tag(Bool?.some(false))
        Text("Yes").tag(Bool?.some(true))
      }
      .pickerStyle(.segmented)
      .accessibilityElement(children: .contain)
      .accessibilityLabel(title)
    }
  }
}

private extension AssembledMessage.UpdateItem {
  var label: LocalizedStringKey {
    switch self {
    case .results: return "Results"
    case .film: return "Film"
    case .grades: return "Grades or test scores"
    case .position: return "Position or role"
    }
  }
}

private extension AssembledMessage.AreaCoachQuestion {
  var label: LocalizedStringKey {
    switch self {
    case .area: return "Who recruits my area"
    case .staff: return "Who to contact at a school with a small staff"
    }
  }
}

private extension ThanksFor {
  var label: LocalizedStringKey {
    switch self {
    case .event: return "An event"
    case .camp: return "Their camp"
    case .call: return "A call"
    case .visit: return "A campus visit"
    }
  }
}

private extension ReplyKind {
  var label: LocalizedStringKey {
    switch self {
    case .answer: return "Answer their message"
    case .visit: return "Ask for a visit"
    case .standing: return "Ask where I stand"
    case .offerTime: return "Ask for time on an offer"
    case .decline: return "Turn down an offer"
    }
  }
}
