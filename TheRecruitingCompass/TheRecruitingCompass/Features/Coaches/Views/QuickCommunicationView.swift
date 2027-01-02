import MessageUI
import SwiftUI

/// Quick Communication sheet: pick a goal, answer its questions, then preview, edit and send.
/// Splitting the flow across pushed screens keeps each one short. Mirrors web
/// `CommunicationPanel.vue` and `MessageComposer.vue`.
struct QuickCommunicationView: View {
  let context: QuickCommunicationContext
  /// Fired once on a confirmed send, before the sheet dismisses — lets a presenter refresh
  /// state the send just changed (e.g. the dashboard follow-up list dropping this coach).
  var onSent: (() -> Void)?

  @State private var viewModel: QuickCommunicationViewModel
  @State private var goals: MessageGoalsViewModel
  @State private var readiness: OutreachReadinessViewModel
  @State private var periodNote = PeriodNoteViewModel()
  @State private var path = NavigationPath()
  @State private var activeComposer: ActiveComposer?
  @State private var showInfoToast = false
  @State private var infoMessage: String?
  @State private var showMetricsSheet = false
  @State private var showEventsSheet = false
  @State private var profilePage: ProfilePage?
  @State private var isSendingDirectMessage = false
  /// Errors on "Complete your info" stay quiet until the first try to continue.
  @State private var triedToContinue = false
  @FocusState private var focusedField: String?
  @Environment(\.openURL) private var openURL
  @Environment(\.dismiss) private var dismiss
  @Environment(FamilyManager.self) private var familyManager
  @Environment(AuthManager.self) private var authManager
  @Environment(NuxProgressManager.self) private var nuxProgressManager

  init(context: QuickCommunicationContext, onSent: (() -> Void)? = nil, goals: MessageGoalsViewModel? = nil) {
    self.context = context
    self.onSent = onSent
    let composer = goals?.composer
      ?? QuickCommunicationViewModel(coach: context.coach, schoolName: context.schoolName)
    let goals = goals ?? MessageGoalsViewModel(composer: composer, event: context.event)
    goals.tapped = context.channel
    _viewModel = State(initialValue: composer)
    _goals = State(initialValue: goals)
    _readiness = State(initialValue: OutreachReadinessViewModel(composer: composer))
  }

  private enum ActiveComposer: Identifiable {
    case mail, message
    var id: Self { self }
  }

  var body: some View {
    content
      .writeGated(by: viewModel.writeGate, closesScreen: true)
      .featureGated(.athleteMessages)
  }

  @ViewBuilder
  private var content: some View {
    NavigationStack(path: $path) {
      Group {
        if context.event == nil { goalList } else { eventStart }
      }
      .loadsPeriodNote(periodNote, schoolId: context.coach.schoolId)
      .toast(isShowing: $showInfoToast, message: $infoMessage, type: .info, duration: 3.0)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Done") { dismiss() }
        }
        if context.event == nil {
          ToolbarItem(placement: .primaryAction) {
            NavigationLink(value: QuickCommDestination.manageTemplates) {
              Text("Templates")
                .accessibilityLabel("Manage templates")
            }
          }
        }
      }
      .navigationDestination(for: QuickCommDestination.self) { destination in
        switch destination {
        case .manageTemplates:
          CommunicationTemplatesView()
        }
      }
      .navigationDestination(for: QuickCommStep.self) { step in
        switch step {
        case .form:
          formScreen
        case .edit:
          editScreen
        case .preview:
          previewScreen
        }
      }
      .task {
        goals.isParent = isParent
        viewModel.isParent = isParent
        // Runs again on the way back; only the templates can have been edited in the meantime.
        guard !goals.isReady else { return await viewModel.loadTemplates() }
        readiness.isParent = isParent
        let account = authManager.user?.id
        let athleteUserId = familyManager.selectedAthlete?.userId
        // That athlete belongs to the account that opened the sheet.
        let accessToken = Self.accessTokenSource(for: authManager)
        viewModel.configureContext(
          loggedBy: account,
          familyUnitId: familyManager.currentMember?.familyUnitId,
          athleteUserId: athleteUserId,
          accessToken: accessToken
        )
        async let choices: Void = readiness.load(
          athleteId: athleteUserId == account ? nil : athleteUserId, accessToken: accessToken)
        await goals.load()
        await choices
      }
      .accessibilityIdentifier("quickCommunicationView")
    }
  }

  @ViewBuilder
  private var goalList: some View {
    MessageGoalList(
      goals: goals,
      recipientLine: viewModel.recipientLine,
      periodNote: outreachNote,
      instagramHandle: context.coach.contactInstagram,
      onPick: { goal in
        goals.begin(goal)
        viewModel.detailsAskedAbove = goal == .intro ? OutreachReadiness.coveredDetails : []
        path.append(QuickCommStep.form)
      },
      onWriteOwn: {
        goals.beginOwn()
        path.append(QuickCommStep.edit)
      },
      onPickSaved: { template in
        goals.beginSaved(template)
        viewModel.detailsAskedAbove = []
        path.append(viewModel.hasMissingInfo || viewModel.usesEvent ? QuickCommStep.form : .preview)
      },
      onOpenInstagram: { url in
        Task {
          guard await viewModel.checkGuardianLock() else {
            infoMessage = viewModel.sendWarning
            showInfoToast = true
            return
          }
          openURL(url)
          await viewModel.logInstagramDM()
        }
      }
    )
    .navigationTitle("Quick communication")
    .navigationBarTitleDisplayMode(.inline)
  }

  /// Opened from an event, the message is settled, so it starts with what's left to fill in.
  @ViewBuilder
  private var eventStart: some View {
    if !goals.isReady {
      ProgressView("Loading your message…").frame(maxWidth: .infinity, maxHeight: .infinity)
    } else if goals.loadFailed {
      VStack(spacing: 12) {
        Text("Couldn't load your message. Check your connection and try again.")
          .multilineTextAlignment(.center)
        Button("Try again") { Task { await goals.load() } }.frame(minHeight: 44)
      }
      .font(.brand(.body))
      .padding()
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      formScreen
    }
  }

  private var isParent: Bool { familyManager.currentMember?.isParent == true }

  private var outreachNote: String? { periodNote.outreachNote(schoolId: context.coach.schoolId) }

  /// Tokens for the account signed in now; nil once another account is.
  static func accessTokenSource(for authManager: any AuthManaging) -> () async -> String? {
    let account = authManager.user?.id
    return {
      let token = await authManager.currentAccessToken()
      return authManager.user?.id == account ? token : nil
    }
  }

  // MARK: - Edit

  /// Write a message from scratch, or change the words of one that's been filled in.
  @ViewBuilder
  private var editScreen: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        if isParent { ParentWritingWarning() }
        firstContactNotes(isWritten: true)
        if goals.start == .own { MessageChannelPicker(goals: goals) }
        if viewModel.channel == .email {
          QuickCommSubjectField(subject: subjectBinding)
        }
        QuickCommBodyEditor(
          text: bodyBinding,
          characterCount: viewModel.cleanBody.count,
          limit: viewModel.bodyLimit,
          overLimit: viewModel.textBodyOverLimit
        )
        ClosingNudgeSection(composer: viewModel)
      }
      .padding()
    }
    .navigationTitle(goals.start == .own ? "Write my own" : "Edit message")
    .navigationBarTitleDisplayMode(.inline)
    .safeAreaInset(edge: .bottom) {
      stepButton("Continue", id: "quickCommEditContinue") {
        if goals.start == .own { path.append(QuickCommStep.preview) } else { path.removeLast() }
      }
      .disabled(viewModel.cleanBody.isEmpty)
    }
  }

  private func stepButton(
    _ title: LocalizedStringKey, id: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title)
        .font(.brand(.body, weight: .medium))
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }
    .buttonStyle(.borderedProminent)
    .padding()
    .background(.bar)
    .accessibilityIdentifier(id)
  }

  private func firstContactNotes(isWritten: Bool) -> some View {
    FirstContactNotes(goals: goals, isParent: isParent, athleteName: athleteName, isWritten: isWritten)
  }

  // MARK: - Form

  private var formTitle: LocalizedStringKey {
    switch goals.start {
    case .goal(let goal): goal.title
    case .event: "Write to \(context.coach.firstName)"
    case .own, .saved, nil: "Complete your info"
    }
  }

  /// The goal's choices and every detail the message still needs, on one screen.
  @ViewBuilder
  private var formScreen: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        if isParent { ParentWritingWarning() }
        firstContactNotes(isWritten: false)
        if context.event != nil {
          QuickCommRecipientSection(recipientLine: viewModel.recipientLine)
          ContactRuleNote(window: goals.replyWindow)
          if let outreachNote { PeriodNoteBanner(text: outreachNote) }
        }
        if goals.start == .goal(.intro) {
          ReadinessCheck(readiness: readiness, profilePage: $profilePage, showsMetrics: $showMetricsSheet)
        }
        MessageGoalForm(goals: goals)
        if triedToContinue, let blocked = goals.blocked {
          Text(blocked)
            .font(.brand(.subheadline, weight: .medium))
            .foregroundStyle(Color.errorRed)
            .accessibilityIdentifier("messageGoalBlocked")
        }
        if goals.canPickEvent {
          QuickCommEventPicker(viewModel: viewModel)
        }
        if viewModel.isEdited && goals.start != .event {
          Text("You edited this message. Changing a choice above starts it over.")
            .font(.brand(.caption))
            .foregroundStyle(Color.warningOrange)
            .accessibilityIdentifier("messageGoalEditedNotice")
        }
        let required = viewModel.missingInfoFields.filter(\.isRequired)
        let gaps = viewModel.profileGaps
        let optional = viewModel.optionalFields.filter { field in
          if case .profile = field.editor { return false }
          return true
        }
        if !(required.isEmpty && optional.isEmpty && gaps.isEmpty) {
          Text(required.isEmpty
            ? "These are optional. They make your message stronger."
            : "Your message needs the required details before you can send it. The optional ones make it stronger.")
            .font(.brand(.caption))
            .foregroundStyle(.secondary)
        }
        missingInfoGroup("Required", fields: required, isParent: isParent)
        missingInfoGroup("Optional", fields: optional, isParent: isParent)
        if viewModel.offersHometownSave {
          Toggle("Save this hometown to my profile for next time", isOn: $viewModel.savesHometown)
            .font(.brand(.subheadline))
            .frame(minHeight: 44)
            .accessibilityIdentifier("quickCommSaveHometown")
        }
        if !gaps.isEmpty {
          ProfileGaps(
            gaps: gaps, showsFilmTip: viewModel.optionalFields.contains { $0.id == "videoLink" },
            onEdit: { profilePage = $0 })
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding()
    }
    .navigationTitle(formTitle)
    .navigationBarTitleDisplayMode(.inline)
    .sheet(isPresented: $showMetricsSheet, onDismiss: {
      Task { await viewModel.loadResolverInputs() }  // pick up any metric just added
    }) {
      NavigationStack { PerformanceDashboardView() }
    }
    .sheet(item: $profilePage, onDismiss: {
      Task {  // pick up any detail or video just added
        await viewModel.loadResolverInputs()
        await viewModel.loadVideoLinks()
      }
    }, content: ProfilePageSheet.init)
    .sheet(isPresented: $showEventsSheet, onDismiss: {
      Task { await viewModel.loadResolverInputs() }  // pick up any event just added
    }, content: {
      if let userId = familyManager.selectedAthlete?.userId ?? authManager.user?.id,
         let familyUnitId = familyManager.familyUnitId {
        NavigationStack {
          CreateEventView(
            eventsService: EventsServiceImpl(), userId: userId, familyUnitId: familyUnitId
          ) { _ in showEventsSheet = false }
        }
      }
    })
    .onAppear { triedToContinue = false }
    // Making that choice can add fields the athlete hasn't had a chance to fill.
    .onChange(of: goals.blocked) { triedToContinue = false }
    .safeAreaInset(edge: .bottom) {
      stepButton("Continue", id: "quickCommCompleteInfoContinue", action: continueToPreview)
    }
  }

  private func continueToPreview() {
    if let blocked = goals.blocked {
      triedToContinue = true
      AccessibilityNotification.Announcement(blocked).post()
      return
    }
    if let blank = viewModel.blankRequiredFields(isParent: isParent).first {
      triedToContinue = true
      focusedField = blank.id
      AccessibilityNotification.Announcement(
        String(localized: "\(blank.title). Add this to send your message.")).post()
      return
    }
    // Navigate FIRST so this screen leaves instantly — committing before navigating lets
    // the async re-resolve flip `shouldPromptQuestionnaire` while this screen is still
    // on top, dropping the questionnaire row mid-commit. Authored answers already resolve
    // live; the questionnaire and major fill into the preview.
    path.append(QuickCommStep.preview)
    Task { await viewModel.commitMissingInfo() }
  }

  private var athleteName: String {
    familyManager.selectedAthlete?.user?.fullName ?? ParentRestriction.fallbackAthleteName
  }

  @ViewBuilder
  private func missingInfoGroup(
    _ heading: LocalizedStringKey, fields: [QuickCommunicationViewModel.MissingInfoField],
    isParent: Bool) -> some View {
    if !fields.isEmpty {
      Text(heading)
        .font(.brand(.headline))
        .accessibilityAddTraits(.isHeader)
      ForEach(fields) { field in
        let answer = viewModel.authoredValues[field.id].nonBlankTrimmed
        if isParent && !field.editableByParent, let answer {
          VStack(alignment: .leading, spacing: 6) {
            Text(field.title)
              .font(.brand(.subheadline, weight: .medium))
            Text(answer)
              .font(.brand(.body))
          }
          .accessibilityElement(children: .combine)
        } else {
          missingInfoRow(field, isParent: isParent)
        }
        if isParent && !field.editableByParent {
          if answer == nil { Text(field.isRequired
            ? "Required. Ask \(athleteName) to add this."
            : "Ask \(athleteName) to add this.")
            .font(.brand(.caption))
            .foregroundStyle(.secondary)
          }
        } else if triedToContinue
          && viewModel.blankRequiredFields(isParent: isParent).contains(where: { $0.id == field.id }) {
          Text("Add this to send your message.")
            .font(.brand(.caption, weight: .medium))
            .foregroundStyle(Color.errorRed)
            .accessibilityIdentifier("quickCommRequiredError")
        }
      }
    }
  }

  /// Renders one missing-info field with the editor its descriptor calls for.
  @ViewBuilder
  private func missingInfoRow(
    _ field: QuickCommunicationViewModel.MissingInfoField, isParent: Bool) -> some View {
    switch field.editor {
    case .text(let multiline):
      if !field.suggestions.isEmpty {
        ClosingStarterList(starters: field.suggestions, text: viewModel.missingInfoBinding(for: field))
      }
      QuickCommSpecificityField(
        title: field.title,
        prompt: field.prompt,
        text: viewModel.missingInfoBinding(for: field),
        disabled: isParent && !field.editableByParent,
        singleLine: !multiline,
        isRequired: field.isRequired,
        flag: viewModel.isUneditedStarter(field) ? field.flag : nil,
        fieldId: field.id,
        focusedField: $focusedField)
    case .boolean:
      QuickCommQuestionnaireField(
        title: field.title,
        prompt: field.prompt,
        completed: $viewModel.questionnaireMarkedCompleted)
    case .film:
      QuickCommFilmField(
        title: field.title,
        prompt: field.prompt,
        films: viewModel.savedFilms,
        link: viewModel.missingInfoBinding(for: field),
        isRequired: field.isRequired,
        fieldId: field.id,
        focusedField: $focusedField)
    case .profile(let page):
      VStack(alignment: .leading, spacing: 6) {
        Text(field.title)
          .font(.brand(.subheadline, weight: .medium))
        if !isParent || field.editableByParent {
          Text(field.prompt)
            .font(.brand(.caption))
            .foregroundStyle(.secondary)
          EditInProfileButton(page: page, detail: field.title) { profilePage = $0 }
        }
      }
    case .metricLink:
      QuickCommAddMetricCTA { showMetricsSheet = true }
    case .eventsLink:
      VStack(alignment: .leading, spacing: 6) {
        Text(field.title)
          .font(.brand(.subheadline, weight: .medium))
        Text(field.prompt)
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
        Button("Add an event") { showEventsSheet = true }
          .frame(minHeight: 44)
          .disabled(familyManager.familyUnitId == nil)
          .accessibilityIdentifier("quickCommAddEvent")
      }
    }
  }

  // MARK: - Preview and send

  @ViewBuilder
  private var previewScreen: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        if isParent { ParentWritingWarning() }
        firstContactNotes(isWritten: true)
        if let notice = viewModel.hometownNotice {
          Text(notice)
            .font(.brand(.caption))
            .foregroundStyle(Color.warningOrange)
            .accessibilityIdentifier("quickCommHometownNotice")
        }
        if let outreachNote { PeriodNoteBanner(text: outreachNote) }
        let preview = UnresolvedTokenHighlighter.attributed(
          viewModel.cleanBody, tokenColor: .warningOrange, nameOf: viewModel.label(for:))
        QuickCommBodyPreview(
          subject: viewModel.channel == .email ? viewModel.cleanSubject : nil,
          preview: preview, plainBody: String(preview.characters))
        Button("Edit message") {
          if goals.start == .own { path.removeLast() } else { path.append(QuickCommStep.edit) }
        }
        .font(.brand(.subheadline, weight: .medium))
        .frame(minHeight: 44)
        .accessibilityIdentifier("quickCommEditMessage")
        ClosingNudgeSection(composer: viewModel)
        if !viewModel.missingRequiredNames.isEmpty {
          Text("Add this to send your message: \(viewModel.missingRequiredNames.joined(separator: ", "))")
            .font(.brand(.caption))
            .foregroundStyle(Color.warningOrange)
            .accessibilityIdentifier("quickCommUnresolvedNotice")
          Button("Fill in missing details") { path.removeLast() }
            .font(.brand(.caption, weight: .medium))
            .frame(minHeight: 44)
            .accessibilityIdentifier("quickCommFillMissing")
        }
        if viewModel.textBodyOverLimit, let limit = viewModel.bodyLimit {
          Text("Message is \(viewModel.textOverLimitCount) characters over the \(limit)-character limit. Shorten it to send.")
            .font(.brand(.caption))
            .foregroundStyle(Color.warningOrange)
            .accessibilityIdentifier("quickCommOverLimitNotice")
        }
        PreSendCheckSection(issues: viewModel.preSendIssues)
        if let warning = viewModel.sendWarning {
          Text(warning)
            .font(.brand(.caption))
            .foregroundStyle(Color.warningOrange)
            .accessibilityIdentifier("quickCommSendWarning")
        }
      }
      .padding()
    }
    .navigationTitle("Preview")
    .navigationBarTitleDisplayMode(.inline)
    .task { nuxProgressManager.completeItem(.previewTemplate) }
    .safeAreaInset(edge: .bottom) {
      QuickCommActionsSection(
        channel: viewModel.channel,
        coachEmail: context.coach.email ?? "",
        sendDisabled: viewModel.isSendBlocked || isSendingDirectMessage,
        onSendEmail: handleSendEmail,
        onSendText: handleSendText,
        onSendDirectMessage: handleSendDirectMessage
      )
      .padding()
      .background(.bar)
    }
    // Presentation lives on the preview screen — the view that triggers it. Bound to the
    // NavigationStack root instead, these fail to present over the pushed preview.
    .sheet(item: $activeComposer) { composer in
      composerSheet(for: composer)
    }
    .toast(isShowing: $showInfoToast, message: $infoMessage, type: .info, duration: 3.0)
  }

  // MARK: - Edit bindings

  /// Writes real changes into the VM overrides; an editor also sets its text on appearing.
  private var subjectBinding: Binding<String> {
    Binding(get: { viewModel.editableSubject },
            set: { if $0 != viewModel.editableSubject { viewModel.editedSubject = $0 } })
  }
  private var bodyBinding: Binding<String> {
    Binding(get: { viewModel.editableBody },
            set: { if $0 != viewModel.editableBody { viewModel.editedBody = $0 } })
  }

  // MARK: - Send handling

  /// Present the in-app mail composer when the device can send mail; otherwise fall back to the
  /// `mailto:` hand-off and log NOTHING (an external hand-off can't confirm the send).
  private func handleSendEmail() {
    Task {
      guard await viewModel.evaluateGuardrails(.email) else { return }  // blocked or armed → stop
      if MFMailComposeViewController.canSendMail() {
        activeComposer = .mail
        goals.handedOff()
      } else if let url = viewModel.mailtoURL() {
        openURL(url)
        goals.handedOff()
        infoMessage = String(localized: "Log it from Interactions once sent.")
        showInfoToast = true
      }
    }
  }

  /// Present the in-app message composer when the device can send texts; otherwise fall back to the
  /// `sms:` hand-off and log NOTHING.
  private func handleSendText() {
    Task {
      guard await viewModel.evaluateGuardrails(.text) else { return }
      if MFMessageComposeViewController.canSendText() {
        activeComposer = .message
        goals.handedOff()
      } else if let url = viewModel.smsURL() {
        openURL(url)
        goals.handedOff()
        infoMessage = String(localized: "Log it from Interactions once sent.")
        showInfoToast = true
      }
    }
  }

  /// Instagram can't take a message from another app, so copy it for the athlete to paste. We can't
  /// see whether they send it, so it's logged on the tap, like opening their profile.
  private func handleSendDirectMessage() {
    guard !isSendingDirectMessage, let url = viewModel.instagramURL else { return }
    isSendingDirectMessage = true
    Task {
      defer { isSendingDirectMessage = false }
      guard await viewModel.evaluateGuardrails(.dm) else { return }
      UIPasteboard.general.string = viewModel.messageBody
      // Instagram takes over the screen, and iOS would suspend the app before the log is saved.
      var saving = UIBackgroundTaskIdentifier.invalid
      func endSaving() {
        UIApplication.shared.endBackgroundTask(saving)
        saving = .invalid
      }
      saving = UIApplication.shared.beginBackgroundTask { endSaving() }
      defer { endSaving() }
      openURL(url)
      goals.handedOff()
      await viewModel.logMessageSend(.dm)
      await viewModel.logSend(.dm)
      dismissAfterSend()
    }
  }

  @ViewBuilder
  private func composerSheet(for composer: ActiveComposer) -> some View {
    switch composer {
    case .mail:
      MailComposeView(
        recipients: [context.coach.email].compactMap { $0 },
        subject: viewModel.cleanSubject.isEmpty ? viewModel.selectedTemplate?.name : viewModel.cleanSubject,
        body: viewModel.messageBody,
        onResult: { result, _ in handleMailResult(result) }
      )
      .ignoresSafeArea()
    case .message:
      MessageComposeView(
        recipients: [context.coach.phone].compactMap { $0 },
        body: viewModel.messageBody,
        onResult: { handleMessageResult($0) }
      )
      .ignoresSafeArea()
    }
  }

  /// Log ONLY on a confirmed `.sent`, then close the whole sheet so the user lands back on
  /// wherever they opened Quick Comm (coach detail / list / dashboard) instead of being
  /// stranded on the preview screen behind several back taps. `.cancelled`/`.saved`/`.failed`
  /// log nothing and stay on preview so the send can be retried.
  private func handleMailResult(_ result: MFMailComposeResult) {
    guard result == .sent else { return }
    Task {
      await viewModel.logMessageSend(.email)   // best-effort API log (Phase 3)
      await viewModel.logSend(.email)          // existing interaction log
      dismissAfterSend()
    }
  }

  private func handleMessageResult(_ result: MessageComposeResult) {
    guard result == .sent else { return }
    Task {
      await viewModel.logMessageSend(.text)
      await viewModel.logSend(.text)
      dismissAfterSend()
    }
  }

  /// Drop the mail/message composer state, notify the presenter, and dismiss the sheet.
  private func dismissAfterSend() {
    activeComposer = nil
    onSent?()
    dismiss()
  }
}

private enum QuickCommStep: Hashable {
  case form, edit, preview
}

private enum QuickCommDestination: Hashable {
  case manageTemplates
}
