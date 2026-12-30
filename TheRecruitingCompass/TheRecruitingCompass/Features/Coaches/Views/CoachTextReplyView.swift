import MessageUI
import SwiftUI

/// Helps an athlete answer a coach's text: what the coach said, a few blanks, then preview, edit,
/// and copy or open in Messages. Never sends anything itself.
struct CoachTextReplyView: View {
  let context: QuickCommunicationContext

  @State private var model: CoachTextReplyViewModel
  @State private var path = NavigationPath()
  @State private var triedToContinue = false
  @State private var isComposing = false
  /// What to do once a parent confirms.
  @State private var pendingHandOff: HandOff?
  @State private var isConfirmingParent = false
  @FocusState private var focusedField: String?
  @Environment(\.openURL) private var openURL
  @Environment(\.dismiss) private var dismiss
  @Environment(FamilyManager.self) private var familyManager
  @Environment(AuthManager.self) private var authManager

  private enum Step: Hashable { case form, preview, edit }
  private enum HandOff { case copy, messages }
  /// What they said, then the preview.
  private static let previewDepth = 2
  private static let sentQuestionID = "sentQuestion"

  init(context: QuickCommunicationContext, model: CoachTextReplyViewModel? = nil) {
    self.context = context
    _model = State(initialValue: model ?? CoachTextReplyViewModel(
      composer: QuickCommunicationViewModel(coach: context.coach, schoolName: context.schoolName)))
  }

  private var composer: QuickCommunicationViewModel { model.composer }
  private var coachName: String { context.coach.firstName }
  private var athleteName: String {
    familyManager.selectedAthlete?.user?.fullName ?? ParentRestriction.fallbackAthleteName
  }

  var body: some View {
    NavigationStack(path: $path) {
      scenarioScreen
        .navigationTitle("A coach texted me")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
        }
        .navigationDestination(for: Step.self) { step in
          switch step {
          case .form: formScreen
          case .preview: previewScreen
          case .edit: editScreen
          }
        }
        .task { await start() }
    }
    .writeGated(by: composer.writeGate, closesScreen: true)
    .featureGated(.athleteMessages)
    .accessibilityIdentifier("coachTextReplyView")
  }

  private func start() async {
    guard !model.isReady else { return }
    let account = authManager.user?.id
    model.configure(
      loggedBy: account,
      familyUnitId: familyManager.currentMember?.familyUnitId,
      athleteUserId: familyManager.selectedAthlete?.userId,
      isParent: familyManager.currentMember?.isParent == true,
      accessToken: {
        let token = await authManager.currentAccessToken()
        return authManager.user?.id == account ? token : nil
      })
    await model.load()
  }

  // MARK: - What the coach said

  @ViewBuilder
  private var scenarioScreen: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        QuickCommRecipientSection(recipientLine: composer.recipientLine)
        if !model.isReady {
          ProgressView("Loading your replies…")
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)
        } else if model.loadFailed {
          Text("Couldn't load your replies.")
            .font(.brand(.body))
          Button("Try again") { Task { await model.load() } }
            .frame(minHeight: 44)
            .accessibilityIdentifier("coachTextReplyRetry")
        } else {
          CoachTextScenarioList(coachName: coachName) { said in
            model.pick(said)
            triedToContinue = false
            path.append(Step.form)
            Task { await model.logCoachText() }
          }
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding()
    }
  }

  // MARK: - Blanks

  @ViewBuilder
  private var formScreen: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        if composer.isEdited { editedNotice }
        if model.said == .call { callQuestion }
        if model.reply != nil {
          if model.isCallTimeRequired { callTimeFields }
          ForEach(model.fields, id: \.self, content: fieldRow)
          if model.asksForCallTime && !model.isCallTimeRequired { callTimeFields }
        }
        if model.couldNotLogCoachText { historyNotice }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding()
    }
    .navigationTitle(model.said?.title ?? "Your reply")
    .navigationBarTitleDisplayMode(.inline)
    .safeAreaInset(edge: .bottom) {
      bigButton("Continue", id: "coachTextReplyContinue", action: continueToPreview)
        .padding()
        .background(.bar)
    }
  }

  @ViewBuilder
  private var editedNotice: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("You edited this reply, so changes here won't show in it.")
        .font(.brand(.caption))
        .foregroundStyle(Color.warningOrange)
      Button("Undo my edits") { composer.editedBody = nil }
        .font(.brand(.caption, weight: .medium))
        .frame(minHeight: 44)
        .accessibilityIdentifier("coachTextReplyUndoEdits")
    }
  }

  @ViewBuilder
  private var historyNotice: some View {
    Text("Couldn't add \(coachName)'s text to your history yet. We'll try again before you send.")
      .font(.brand(.caption))
      .foregroundStyle(.secondary)
      .accessibilityIdentifier("coachTextReplyHistoryNotice")
  }

  @ViewBuilder
  private var callQuestion: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("Does their time work for you?")
        .font(.brand(.subheadline, weight: .medium))
        .accessibilityAddTraits(.isHeader)
      choice("Yes, that time works", isOn: model.reply == .callConfirm) { model.answerCall(timeWorks: true) }
        .accessibilityIdentifier("coachTextCallConfirm")
      choice("No, I'll offer another time", isOn: model.reply == .callAlternative) {
        model.answerCall(timeWorks: false)
      }
      .accessibilityIdentifier("coachTextCallAlternative")
      if triedToContinue, model.blocker == .callAnswer { CoachTextErrorLabel(text: "Choose one to keep going.") }
    }
  }

  private func choice(_ label: LocalizedStringKey, isOn: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      HStack(spacing: 12) {
        Image(systemName: isOn ? "largecircle.fill.circle" : "circle")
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

  private func fieldRow(_ field: CoachTextReplyViewModel.Field) -> some View {
    let isLocked = model.isLocked(field)
    return VStack(alignment: .leading, spacing: 6) {
      QuickCommSpecificityField(
        title: field.title, prompt: field.prompt,
        text: composer.authoredBinding(for: field.rawValue),
        disabled: isLocked, singleLine: field == .eventName,
        isRequired: model.isRequired(field.rawValue),
        fieldId: field.rawValue, focusedField: $focusedField)
      if !model.isRequired(field.rawValue) {
        Text("Optional")
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
      }
      if isLocked {
        Text("Ask \(athleteName) to add this.")
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
      } else if triedToContinue, model.blocker == .field(field) {
        CoachTextErrorLabel(text: "Add this to finish your reply.")
      }
    }
  }

  @ViewBuilder
  private var callTimeFields: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(callTimeHeading)
        .font(.brand(.subheadline, weight: .medium))
        .accessibilityAddTraits(.isHeader)
      TextField("Day, like Thursday", text: $model.callDay)
        .textFieldStyle(.roundedBorder)
        .focused($focusedField, equals: "callDay")
        .accessibilityLabel("Day")
        .accessibilityIdentifier("coachTextCallDay")
      TextField("Time, like 6 PM", text: $model.callTime)
        .textFieldStyle(.roundedBorder)
        .accessibilityLabel("Time")
        .accessibilityIdentifier("coachTextCallTime")
      TextField("Time zone, like ET", text: $model.callZone)
        .textFieldStyle(.roundedBorder)
        .textInputAutocapitalization(.characters)
        .accessibilityLabel("Time zone")
        .accessibilityIdentifier("coachTextCallZone")
      if triedToContinue, model.blocker == .callTime {
        CoachTextErrorLabel(text: model.isCallTimeRequired
          ? "Add the day, time and time zone."
          : "Add the day, time and time zone, or clear all three.")
      }
    }
    .font(.brand(.body))
    .autocorrectionDisabled()
  }

  private var callTimeHeading: LocalizedStringKey {
    switch model.reply {
    case .callConfirm: return "When is the call?"
    case .callAlternative: return "What time works for you?"
    default: return "Want to ask for a call? (optional)"
    }
  }

  private func continueToPreview() {
    guard let blocker = model.blocker else {
      triedToContinue = false
      return path.append(Step.preview)
    }
    triedToContinue = true
    let message: String
    switch blocker {
    case .callAnswer:
      message = String(localized: "Choose whether their time works.")
    case .callTime:
      focusedField = "callDay"
      message = String(localized: "Add the day, time and time zone.")
    case .field(let field):
      focusedField = field.rawValue
      message = String(localized: "\(field.title) Add this to finish your reply.")
    }
    AccessibilityNotification.Announcement(message).post()
  }

  // MARK: - Preview, copy and send

  @ViewBuilder
  private var previewScreen: some View {
    ScrollViewReader { scroller in
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          let preview = UnresolvedTokenHighlighter.attributed(
            composer.cleanBody, tokenColor: .warningOrange, nameOf: composer.label(for:))
          QuickCommBodyPreview(subject: nil, preview: preview, plainBody: String(preview.characters))
          Button("Edit reply") { path.append(Step.edit) }
            .font(.brand(.subheadline, weight: .medium))
            .frame(minHeight: 44)
            .accessibilityIdentifier("coachTextReplyEdit")
          CoachTextReplyHints(hints: model.hints, isOnTop: path.count == Self.previewDepth)
          if model.isParent {
            notice("Coaches want to hear from the athlete. It's best if \(athleteName) sends this.")
              .accessibilityIdentifier("coachTextReplyParentNotice")
          }
          if !composer.missingRequiredNames.isEmpty {
            notice("Still needed: \(composer.missingRequiredNames.joined(separator: ", "))")
          } else if composer.textBodyOverLimit {
            notice("Your reply is \(composer.textOverLimitCount) characters too long. Shorten it to send.")
          } else if let reason = model.blockedReason {
            notice("\(reason)").accessibilityIdentifier("coachTextReplyBlocked")
          } else if !model.canHandOff {
            notice("Finish your reply before you send it. Take out any {{ }} or [[ ]].")
          }
          if let warning = model.warning {
            notice("\(warning)").accessibilityIdentifier("coachTextReplyWarning")
          }
          if model.isWaitingToHear {
            CoachTextSentQuestion(
              error: composer.errorMessage, isBusy: model.isBusy, onSent: confirmSent, onNotYet: model.notSent)
              .id(Self.sentQuestionID)
          }
          CoachTextContactRulesNote()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
      }
      // With large text the question lands below the buttons, where nobody would see it.
      .onChange(of: model.isWaitingToHear) { _, isWaiting in
        if isWaiting { withAnimation { scroller.scrollTo(Self.sentQuestionID, anchor: .bottom) } }
      }
    }
    .navigationTitle("Preview")
    .navigationBarTitleDisplayMode(.inline)
    .safeAreaInset(edge: .bottom) { handOffButtons }
    .alert("Coaches want to hear from the athlete", isPresented: $isConfirmingParent) {
      Button("Go ahead anyway") {
        model.parentConfirmed = true
        if let pendingHandOff { handOff(pendingHandOff) }
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("It's best if \(athleteName) sends this from their own phone.")
    }
    .sheet(isPresented: $isComposing) {
      MessageComposeView(
        recipients: [context.coach.phone].compactMap { $0 }, body: composer.messageBody,
        onResult: { result in
          isComposing = false
          if result == .sent { confirmSent() }
        })
        .ignoresSafeArea()
    }
  }

  @ViewBuilder
  private var handOffButtons: some View {
    VStack(spacing: 8) {
      if composer.smsURL() != nil {
        bigButton("Open in Messages", id: "coachTextReplyMessages") { handOff(.messages) }
      }
      Button { handOff(.copy) } label: {
        Label("Copy reply", systemImage: "doc.on.doc")
          .font(.brand(.body, weight: .medium))
          .frame(maxWidth: .infinity, minHeight: 44)
      }
      .buttonStyle(.bordered)
      .accessibilityIdentifier("coachTextReplyCopy")
    }
    .disabled(!model.canHandOff || model.isBusy)
    .padding()
    .background(.bar)
  }

  private func handOff(_ way: HandOff) {
    guard !model.needsParentConfirmation else {
      pendingHandOff = way
      isConfirmingParent = true
      return
    }
    Task {
      guard await model.clearToHandOff() else {
        if let warning = model.warning { AccessibilityNotification.Announcement(warning).post() }
        return
      }
      // They left the preview while this was checking.
      guard path.count == Self.previewDepth else { return }
      switch way {
      case .copy:
        UIPasteboard.general.string = composer.messageBody
        model.handedOff()
        AccessibilityNotification.Announcement(
          String(localized: "Copied. Come back and tell us if you sent it.")).post()
      case .messages where MFMessageComposeViewController.canSendText():
        isComposing = true
      case .messages:
        guard let url = composer.smsURL() else { return }
        openURL(url)
        model.handedOff()
      }
    }
  }

  private func confirmSent() {
    Task {
      if await model.logSent() {
        dismiss()
      } else {
        // Messages said it went but the log failed: leave a way to try again.
        if !model.isWaitingToHear { model.keepWaiting() }
      }
    }
  }

  private func bigButton(_ title: LocalizedStringKey, id: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title)
        .font(.brand(.body, weight: .medium))
        .frame(maxWidth: .infinity, minHeight: 44)
    }
    .buttonStyle(.borderedProminent)
    .accessibilityIdentifier(id)
  }

  // MARK: - Edit

  @ViewBuilder
  private var editScreen: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        QuickCommBodyEditor(
          text: Binding(
            get: { composer.editableBody },
            set: { if $0 != composer.editableBody { composer.editedBody = $0 } }),
          isTextMessage: true, characterCount: composer.cleanBody.count,
          limit: QuickCommunicationViewModel.textLimit, overLimit: composer.textBodyOverLimit)
        CoachTextReplyHints(hints: model.hints)
      }
      .padding()
    }
    .navigationTitle("Edit reply")
    .navigationBarTitleDisplayMode(.inline)
    .safeAreaInset(edge: .bottom) {
      bigButton("Continue", id: "coachTextReplyEditDone") { path.removeLast() }
        .padding()
        .background(.bar)
    }
  }
}

private extension CoachTextReplyView {
  func notice(_ text: LocalizedStringKey) -> some View {
    Label { Text(text) } icon: {
      Image(systemName: "exclamationmark.triangle.fill").accessibilityHidden(true)
    }
    .font(.brand(.caption, weight: .medium))
    .foregroundStyle(Color.warningOrange)
  }
}

private extension CoachTextReplyViewModel.Field {
  var title: String {
    switch self {
    case .answerTheirQuestion: return String(localized: "What's your answer?")
    case .eventName: return String(localized: "What did they invite you to?")
    case .programDetail: return String(localized: "What do you like about their program?")
    case .questionBack: return String(localized: "What do you want to ask them?")
    }
  }

  var prompt: String {
    switch self {
    case .answerTheirQuestion: return String(localized: "One or two honest sentences")
    case .eventName: return String(localized: "Like \"your June camp\"")
    case .programDetail: return String(localized: "One real thing you've noticed, in a full sentence")
    case .questionBack: return String(localized: "One question, in a full sentence")
    }
  }
}
