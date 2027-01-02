import MessageUI
import SwiftUI

private struct ShareURL: Identifiable {
  let id = UUID()
  let url: URL
}

/// Identifies which in-app composer to present for a Send Profile, carrying the
/// resolved message so the result handler can log the send.
private struct ProfileComposerContext: Identifiable {
  let id = UUID()
  let channel: SendProfileChannel
  let message: SendProfileMessage
}

struct CoachDetailView: View {
  let coachId: String
  let allCoaches: [Coach]
  let allSchools: [School]

  @State private var viewModel: CoachDetailViewModel
  @State private var areaCoach: AreaCoachViewModel
  @State private var isMarkingArea = false
  @State private var quickCommunicationContext: QuickCommunicationContext?
  @State private var coachTextReply = CoachTextReplyLaunch()
  @State private var sendProfileVM: SendProfileViewModel
  @State private var shareItem: ShareURL?
  @State private var profileComposer: ProfileComposerContext?
  @State private var pendingChannelChoice: SendProfileMessage?
  @State private var showLogInteraction = false
  @State private var showSocialDMConfirm = false
  @State private var realtimeService: (any CoachDetailRealtimeManaging)?
  @State private var isPushSettled = false
  private let makeRealtimeService: @Sendable () -> any CoachDetailRealtimeManaging
  @Environment(\.sizeCategory) private var sizeCategory
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openURL) private var openURL
  @Environment(\.scenePhase) private var scenePhase
  @Environment(FeatureFlagStore.self) private var featureFlags: FeatureFlagStore?
  @Environment(FamilyManager.self) private var familyManager: FamilyManager?

  init(
    coachId: String,
    allCoaches: [Coach] = [],
    allSchools: [School] = [],
    viewModel: CoachDetailViewModel? = nil,
    sendProfileViewModel: SendProfileViewModel? = nil,
    areaCoachViewModel: AreaCoachViewModel? = nil,
    makeRealtimeService: @escaping @Sendable () -> any CoachDetailRealtimeManaging = { CoachDetailRealtimeService() }
  ) {
    self.makeRealtimeService = makeRealtimeService
    self.coachId = coachId
    self.allCoaches = allCoaches
    self.allSchools = allSchools
    let viewModel = viewModel ?? CoachDetailViewModel(
      coachId: coachId,
      allCoaches: allCoaches,
      allSchools: allSchools
    )
    _viewModel = State(initialValue: viewModel)
    _areaCoach = State(initialValue: areaCoachViewModel ?? AreaCoachViewModel(writeGate: viewModel.writeGate))
    _sendProfileVM = State(initialValue: sendProfileViewModel ?? SendProfileViewModel(
      service: PublicProfileServiceImpl(),
      authManager: AuthManager.shared
    ))
  }

  var body: some View {
    lifecycleModifiers(sheetsAndAlerts(contentBody))
  }

  @ViewBuilder
  private var contentBody: some View {
    Group {
      if viewModel.coach == nil, let error = viewModel.errorMessage {
        ScrollView {
          InlineErrorView(message: error)
            .padding(.top, 100)
        }
      } else {
        SkeletonReveal(isLoading: PushSettle.gate(viewModel.coach, isSettled: isPushSettled) == nil) {
          DetailSkeleton(label: String(localized: "Loading coach details"))
        } content: {
          if let coach = viewModel.coach {
            detailContent(coach: coach)
          }
        }
      }
    }
    .navigationTitle("Coach details")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar(.hidden, for: .tabBar)
    .onPushSettled($isPushSettled)
    .toolbar {
      ToolbarItem(placement: .principal) {
        SaveStatusView(status: viewModel.saveStatus)
      }
      ToolbarItem(placement: .primaryAction) {
        Menu {
          if featureFlags.isEnabled(.athleteMessages) {
            Button {
              if let coach = viewModel.coach {
                quickCommunicationContext = QuickCommunicationContext(
                  coach: coach,
                  schoolName: viewModel.school?.name
                )
              }
            } label: {
              Label("Quick communication", systemImage: "envelope.badge")
            }
            .disabled(viewModel.isLoading || viewModel.coach == nil)
          }

          Button {
            viewModel.startEditing()
          } label: {
            Label("Edit", systemImage: "pencil")
          }
          .disabled(viewModel.isLoading || viewModel.isSaving)

          Button(role: .destructive) {
            viewModel.confirmDelete()
          } label: {
            Label("Delete", systemImage: "trash")
          }
          .disabled(viewModel.isLoading || viewModel.isDeleting)
        } label: {
          Image(systemName: "ellipsis.circle")
            .accessibilityLabel(String(localized: "Coach actions menu"))
        }
      }
    }
    .sensoryFeedback(.success, trigger: viewModel.hapticSuccessTrigger)
  }

  @ViewBuilder
  private func sheetsAndAlerts(_ content: some View) -> some View {
    content
      .writeGated(by: viewModel.writeGate)
      .modifier(AreaCoachMarking(
        isPresented: $isMarkingArea, school: areaSchool, model: areaCoach, viewModel: viewModel,
        familyUnitId: familyManager?.resolvedFamilyUnitId))
      .errorAlert($viewModel.errorMessage, when: viewModel.coach != nil && !viewModel.isEditing)
      .sheet(isPresented: $viewModel.isEditing) {
        if viewModel.editedCoach != nil {
          CoachEditForm(
            editedCoach: viewModel.editableCoachBinding,
            validationErrors: viewModel.validationErrors,
            isSaving: viewModel.isSaving,
            onSave: { await viewModel.saveChanges() },
            onCancel: { viewModel.cancelEditing() }
          )
          .errorAlert($viewModel.errorMessage)
        }
      }
      .sheet(item: $quickCommunicationContext) { context in
        QuickCommunicationView(context: context)
      }
      .coachTextReply(
        $coachTextReply, coaches: [viewModel.coach].compactMap { $0 }, schoolName: viewModel.school?.name)
      .sheet(item: $shareItem) { item in
        ActivityShareSheet(activityItems: [item.url])
      }
      .sheet(item: $profileComposer) { context in
        profileComposerSheet(context)
      }
      .confirmationDialog(
        "Send profile",
        isPresented: channelChoiceBinding,
        titleVisibility: .visible,
        presenting: pendingChannelChoice
      ) { message in
        if let email = message.coachEmail {
          Button("Email \(email)") { presentComposer(.email, message) }
        }
        if let phone = message.coachPhone {
          Button("Text \(phone)") { presentComposer(.text, message) }
        }
        Button("Cancel", role: .cancel) {}
      } message: { _ in
        Text("How would you like to send this profile?")
      }
      .alert(
        "Profile not published",
        isPresented: $sendProfileVM.notPublishedPrompt
      ) {
        Button("Got it") { sendProfileVM.notPublishedPrompt = false }
      } message: {
        Text("Publish your profile before sending it to a coach.")
      }
      .alert(
        "Waiting on your guardian",
        isPresented: $sendProfileVM.guardianPendingPrompt
      ) {
        Button("Got it") { sendProfileVM.guardianPendingPrompt = false }
      } message: {
        Text("Sending your profile to coaches stays locked until your guardian confirms your account.")
      }
      .alert("Send profile", isPresented: sendProfileErrorBinding) {
        Button("Got it") { sendProfileVM.errorMessage = nil }
      } message: {
        Text(sendProfileVM.errorMessage ?? "")
      }
      .confirmationDialog("Delete coach", isPresented: $viewModel.showDeleteConfirmation, titleVisibility: .visible) {
        Button("Delete", role: .destructive) {
          Task {
            await viewModel.deleteCoach()
            if viewModel.deleteSuccessMessage != nil {
              dismiss()
            }
          }
        }
        Button("Cancel", role: .cancel) {}
      } message: {
        Text("Are you sure you want to delete this coach? This action cannot be undone.")
      }
      .sheet(isPresented: $showLogInteraction) {
        logInteractionSheet
      }
      .confirmationDialog(
        socialDMTitle,
        isPresented: $showSocialDMConfirm,
        titleVisibility: .visible
      ) {
        Button("Yes, I sent a DM") {
          Task { await viewModel.confirmSocialDM() }
        }
        Button("Not yet", role: .cancel) {
          viewModel.dismissSocialDM()
        }
      }
  }

  @ViewBuilder
  private func lifecycleModifiers(_ content: some View) -> some View {
    content
      .onChange(of: scenePhase) { _, phase in
        if phase == .active, viewModel.pendingSocialDM != nil {
          showSocialDMConfirm = true
        }
      }
      .refreshable {
        await viewModel.loadDetails()
      }
      .task {
        await viewModel.loadCoach()
        if let schoolId = viewModel.coach?.schoolId { await areaCoach.loadSchool(id: schoolId) }
        await viewModel.loadDetails()
        await subscribeRealtime()
      }
      .modifier(SendProfileLoadModifier(viewModel: sendProfileVM, coachId: coachId))
      .onDisappear {
        let service = realtimeService
        realtimeService = nil
        Task { await service?.unsubscribe() }
      }
      .onChange(of: scenePhase) { _, newValue in
        if newValue == .active {
          Task { await subscribeRealtime() }
        } else if newValue == .background {
          let service = realtimeService
          realtimeService = nil
          Task { await service?.unsubscribe() }
        }
      }
  }

  private func subscribeRealtime() async {
    guard realtimeService == nil else { return }
    let service = makeRealtimeService()
    realtimeService = service
    do {
      try await service.subscribe(coachId: coachId) { [viewModel] in
        Task {
          await viewModel.loadCoach()
          await viewModel.loadDetails()
        }
      }
    } catch {
      // Non-fatal — page still works with pull-to-refresh
    }
  }

  // MARK: - Content

  private func detailContent(coach: Coach) -> some View {
    let rail = CoachDetailRail(
      coach: coach,
      viewModel: viewModel,
      onEdit: { viewModel.startEditing() },
      onDelete: { viewModel.confirmDelete() },
      onEmail: { presentQuickCommunication(coach, channel: .email) },
      onText: { presentQuickCommunication(coach, channel: .text) },
      onCall: { openChannel(.call(coach.phone ?? ""), value: coach.phone) },
      onTwitter: { openSocial(.twitter, coach: coach) },
      onInstagram: { openSocial(.instagram, coach: coach) },
      onLog: { showLogInteraction = true },
      recruitsMyArea: areaSchool?.areaCoachId == coach.id,
      onToggleArea: areaSchool.map { school in { toggleAreaCoach(coach, school: school) } }
    )

    return AdaptiveDetailLayout(sidebarPlacement: .leading, sidebarWidth: 340) {
      VStack(alignment: .leading, spacing: 16) {
        coachTextReplyEntry(coach: coach)
        insightsSection(coach: coach)

        SectionCard(label: "Interactions history") {
          CoachInteractionsLogSection(viewModel: viewModel)
        }

        sendProfileSection(coach: coach)
      }
    } sidebar: {
      rail
    } compact: {
      // Who + how-to-reach first, then activity history, then low-priority
      // record-keeping (notes/tags/meta) last — matches the regular-width
      // reading order instead of dumping the whole sidebar after content.
      VStack(alignment: .leading, spacing: 16) {
        rail.identitySection
        coachTextReplyEntry(coach: coach)
        insightsSection(coach: coach)
        SectionCard(label: "Interactions history") {
          CoachInteractionsLogSection(viewModel: viewModel)
        }
        sendProfileSection(coach: coach)
        rail.recordSection
      }
    }
  }

  private func toggleAreaCoach(_ coach: Coach, school: School) {
    AreaCoachMarking.toggle(coach, school: school, model: areaCoach, viewModel: viewModel, isMarking: $isMarkingArea)
  }

  /// Read fresh when possible: the copy passed in may predate a change made elsewhere.
  private var areaSchool: School? { areaCoach.school ?? viewModel.school }

  private func coachTextReplyEntry(coach: Coach) -> some View {
    CoachTextReplyEntry(coaches: [coach], schoolName: viewModel.school?.name, launch: $coachTextReply)
  }

  @ViewBuilder
  private func insightsSection(coach: Coach) -> some View {
    if let insights = viewModel.coachInsights {
      CoachAlertsSection(insights: insights)
      SectionCard { CoachStatsGrid(insights: insights) }
      SectionCard { CoachAnalyticsCard(insights: insights) }
    }
  }

  private func presentQuickCommunication(_ coach: Coach, channel: QuickCommunicationViewModel.SendChannel) {
    quickCommunicationContext = QuickCommunicationContext(
      coach: coach, schoolName: viewModel.school?.name, channel: channel)
  }

  private func openChannel(_ type: CommunicationType, value: String?) {
    guard let value, let url = type.url(for: value) else { return }
    openURL(url)
  }

  /// Open the coach's social profile, then arm the return-confirmation prompt so
  /// the app can ask (on foreground) whether a DM was actually sent.
  private func openSocial(_ channel: CoachDetailViewModel.SocialChannel, coach: Coach) {
    let handle = channel == .twitter ? coach.twitterHandle : coach.instagramHandle
    let type: CommunicationType = channel == .twitter
      ? .twitter(handle ?? "")
      : .instagram(handle ?? "")
    if let handle, let url = type.url(for: handle) {
      openURL(url)
      viewModel.armSocialDM(channel)
    }
  }

  /// Only offered once the profile is published — an unpublished profile has
  /// nothing shareable, so the action is hidden rather than shown-then-blocked.
  /// Once a link exists for this coach, also offers copy-link + view stats
  /// (parity with the web coach page).
  /// Send Profile composes outreach addressed to the coach, so it follows the `athlete_messages` switch.
  @MainActor
  static func allowsSendProfile(isPublished: Bool, flags: FeatureFlagStore?) -> Bool {
    isPublished && flags.isEnabled(.athleteMessages)
  }

  @ViewBuilder
  private func sendProfileSection(coach: Coach) -> some View {
    if Self.allowsSendProfile(isPublished: sendProfileVM.isPublished, flags: featureFlags) {
      SectionCard(label: "Send recruiting profile") {
        VStack(alignment: .leading, spacing: 8) {
          if familyManager?.currentMember?.isParent == true { ParentWritingWarning() }
          Button {
            startSendProfile(coach: coach)
          } label: {
            Label("Send profile", systemImage: "square.and.arrow.up")
              .font(.brand(.body))
          }
          .buttonStyle(.bordered)
          .accessibilityLabel(String(localized: "Send Profile"))

          if sendProfileVM.trackingURL != nil {
            profileLinkStats
          }
        }
      }
    }
  }

  @ViewBuilder
  private var profileLinkStats: some View {
    if let count = sendProfileVM.viewCount {
      Text("Viewed \(count) \(count == 1 ? "time" : "times")")
        .font(.brand(.caption))
        .foregroundStyle(.secondary)
    }
    Button {
      guard !viewModel.writeGate.blocksWrite() else { return }
      sendProfileVM.copyTrackingLink()
    } label: {
      Label(
        sendProfileVM.linkCopied ? "Copied" : "Copy Link",
        systemImage: sendProfileVM.linkCopied ? "checkmark" : "doc.on.doc"
      )
      .font(.brand(.caption))
      .symbolSwap(on: sendProfileVM.linkCopied, bounce: false)
    }
    .buttonStyle(.borderless)
    .accessibilityLabel(String(localized: "Copy profile link"))
    .onChange(of: sendProfileVM.linkCopied) { _, copied in
      guard copied else { return }
      AccessibilityNotification.Announcement(String(localized: "Copied")).post()
    }
  }

  private var sendProfileErrorBinding: Binding<Bool> {
    Binding(
      get: { sendProfileVM.errorMessage != nil },
      set: { if !$0 { sendProfileVM.errorMessage = nil } }
    )
  }

  private var channelChoiceBinding: Binding<Bool> {
    Binding(
      get: { pendingChannelChoice != nil },
      set: { if !$0 { pendingChannelChoice = nil } }
    )
  }

  /// Resolve the profile URL + boilerplate, then route to the matching channel.
  private func startSendProfile(coach: Coach) {
    guard featureFlags.isEnabled(.athleteMessages) else { return }
    // The public profile is hidden while the plan is read-only, so the coach would get a link that doesn't work.
    guard !viewModel.writeGate.blocksWrite() else { return }
    Task {
      switch await sendProfileVM.prepare(for: coach) {
      case let .email(message): presentComposer(.email, message)
      case let .text(message): presentComposer(.text, message)
      case let .choice(message): pendingChannelChoice = message
      case let .share(url): shareItem = ShareURL(url: url)
      case .notPublished, .guardianPending, .failed: break  // alerts bound to the VM
      }
    }
  }

  /// Present the in-app composer when the device can send; otherwise fall back to
  /// the system share sheet (and log nothing — an external hand-off can't confirm).
  private func presentComposer(_ channel: SendProfileChannel, _ message: SendProfileMessage) {
    guard featureFlags.isEnabled(.athleteMessages) else { return }
    switch channel {
    case .email:
      if MFMailComposeViewController.canSendMail() {
        profileComposer = ProfileComposerContext(channel: .email, message: message)
      } else {
        shareItem = ShareURL(url: message.url)
      }
    case .text:
      if MFMessageComposeViewController.canSendText() {
        profileComposer = ProfileComposerContext(channel: .text, message: message)
      } else {
        shareItem = ShareURL(url: message.url)
      }
    }
  }

  /// Log ONLY on a confirmed `.sent`; cancel/save/fail record nothing.
  @ViewBuilder
  private func profileComposerSheet(_ context: ProfileComposerContext) -> some View {
    switch context.channel {
    case .email:
      MailComposeView(
        recipients: [context.message.coachEmail].compactMap { $0 },
        subject: context.message.subject,
        body: context.message.emailBody,
        onResult: { result, _ in
          guard result == .sent else { return }
          Task { await sendProfileVM.logSend(.email, message: context.message) }
        }
      )
      .ignoresSafeArea()
    case .text:
      MessageComposeView(
        recipients: [context.message.coachPhone].compactMap { $0 },
        body: context.message.textBody,
        onResult: { result in
          guard result == .sent else { return }
          Task { await sendProfileVM.logSend(.text, message: context.message) }
        }
      )
      .ignoresSafeArea()
    }
  }

  private var socialDMTitle: String {
    guard let pending = viewModel.pendingSocialDM else { return "" }
    let channel = pending.channel == .twitter ? "Twitter" : "Instagram"
    return String(localized: "Did you send \(pending.coachName) a DM on \(channel)?")
  }

  @ViewBuilder
  private var logInteractionSheet: some View {
    if let familyUnitId = viewModel.resolvedFamilyUnitId, let userId = viewModel.currentUserId {
      NavigationStack {
        AddInteractionView(
          interactionsService: InteractionsServiceImpl(supabaseManager: .shared),
          familyUnitId: familyUnitId,
          userId: userId,
          onLogged: { _ in
            showLogInteraction = false
            Task { await viewModel.loadDetails() }
          }
        )
      }
    }
  }

}

#Preview {
  NavigationStack {
    CoachDetailView(
      coachId: "1",
      allCoaches: [
        Coach(
          id: "1",
          firstName: "John",
          lastName: "Smith",
          email: "john@university.edu",
          phone: "555-0123",
          position: "head",
          schoolId: "school-1",
          twitterHandle: "@coachsmith",
          instagramHandle: "@coachsmith",
          notes: "Great recruiter, very responsive",
          lastContactDate: "2026-01-15T10:00:00Z",
          createdAt: "2025-01-01T00:00:00Z",
          updatedAt: "2026-01-15T10:00:00Z"
        )
      ],
      allSchools: [
        School(
          id: "school-1",
          userId: "user-1",
          name: "State University",
          location: "State College, PA",
          city: "State College",
          state: "PA",
          division: "D1",
          conference: "Big Ten",
          ranking: 25,
          isFavorite: false,
          website: nil,
          faviconUrl: nil,
          twitterHandle: nil,
          instagramHandle: nil,
          ncaaId: nil,
          status: "interested",
          statusChangedAt: nil,
          notes: nil,
          pros: [],
          cons: [],
          offerDetails: nil,
          academicInfo: nil,
          amenities: nil,
          coachingPhilosophy: nil,
          coachingStyle: nil,
          recruitingApproach: nil,
          communicationStyle: nil,
          successMetrics: nil,
          familyUnitId: "family-1",
          createdBy: nil,
          updatedBy: nil,
          createdAt: "2025-01-01T00:00:00Z",
          updatedAt: "2025-01-01T00:00:00Z"
        )
      ]
    )
  }
}
