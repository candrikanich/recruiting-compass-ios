import SwiftUI

struct AddInteractionView: View {
  @State private var viewModel: AddInteractionViewModel
  @Environment(\.dismiss) private var dismiss
  @Environment(\.horizontalSizeClass) private var sizeClass
  @State private var hapticSuccessTrigger = 0
  @State private var hapticErrorTrigger = 0
  @FocusState private var focusedField: String?

  private let schoolsService: any SchoolsManaging
  private let familyUnitId: String?
  private let userId: String

  /// Called on a successful log with the auto-advance toast message (or nil).
  /// The presenting screen surfaces it, since this view dismisses immediately.
  private let onLogged: (String?) -> Void

  init(
    interactionsService: InteractionsManaging,
    familyUnitId: String?,
    userId: String,
    preselectedSchoolId: String? = nil,
    draftToConfirm: InboundEmailDraft? = nil,
    schoolsService: (any SchoolsManaging)? = nil,
    onLogged: @escaping (String?) -> Void = { _ in }
  ) {
    _viewModel = State(initialValue: AddInteractionViewModel(
      interactionsService: interactionsService,
      familyUnitId: familyUnitId,
      userId: userId,
      preselectedSchoolId: preselectedSchoolId,
      draftToConfirm: draftToConfirm
    ))
    self.schoolsService = schoolsService ?? SchoolsFactory.makeRepository()
    self.familyUnitId = familyUnitId
    self.userId = userId
    self.onLogged = onLogged
  }

  var body: some View {
    Form {
      if viewModel.isLoading {
        LoadingStateView(message: "Loading form data...")
      } else {
        formSections
      }
    }
    // iPad: constrain + center the Form rather than reflowing it into FormContainerView —
    // Form/Section provide grouped-row styling that a plain ScrollView/VStack would lose.
    .frame(maxWidth: sizeClass == .regular ? 672 : .infinity)
    .frame(maxWidth: .infinity)
    .navigationTitle(viewModel.pageTitle)
    .navigationBarTitleDisplayMode(.inline)
    .scrollDismissesKeyboard(.interactively)
    .navigationBarBackButtonHidden(true)
    .keyboardFieldNavigation(focusedField: $focusedField, order: ["subject", "content"])
    .toolbar {
      ToolbarItem(placement: .topBarLeading) {
        Button("Cancel") {
          dismiss()
        }
        .disabled(viewModel.isSubmitting)
        .accessibilityLabel(String(localized: "Cancel and return to school details"))
      }
    }
    .writeGated(by: viewModel.writeGate, closesScreen: true)
    .alert("Error", isPresented: $viewModel.isShowingErrorAlert) {
    } message: {
      if let error = viewModel.errorMessage {
        Text(error)
      }
    }
    .sheet(isPresented: $viewModel.showAddCoachSheet) {
      AddCoachSheet(
          firstName: $viewModel.newCoachForm.firstName,
          lastName: $viewModel.newCoachForm.lastName,
          email: $viewModel.newCoachForm.email,
          role: $viewModel.newCoachForm.role,
          isValid: viewModel.newCoachForm.isValid && !viewModel.isCreatingCoach,
          onSave: {
            Task {
              let success = await viewModel.createNewCoach()
              if success {
                viewModel.showAddCoachSheet = false
                hapticSuccessTrigger += 1
              }
            }
          }
        )
        .errorAlert($viewModel.errorMessage)
      }
    .sheet(isPresented: $viewModel.showOtherCoachSheet) {
      OtherCoachSheet(
        coachName: $viewModel.otherCoachName,
        onContinue: {
          viewModel.handleOtherCoach()
        }
      )
    }
    .sheet(isPresented: $viewModel.showAddSchoolSheet) {
      InteractionAddSchoolSheet(
        schoolsService: schoolsService,
        familyUnitId: familyUnitId,
        userId: userId,
        prefillWebsite: viewModel.schoolWebsitePrefill,
        onSchoolCreated: { newSchool in
          viewModel.selectNewlyCreatedSchool(newSchool)
          viewModel.showAddSchoolSheet = false
        }
      )
    }
    .task {
      await viewModel.loadFormData()
    }
    .sensoryFeedback(.success, trigger: hapticSuccessTrigger)
    .sensoryFeedback(.error, trigger: hapticErrorTrigger)
  }

  // MARK: - Form Sections

  @ViewBuilder
  private var formSections: some View {
    schoolSection
    coachSection
    interactionTypeSection
    directionSection
    dateTimeSection
    detailsSection
    sentimentSection

    if viewModel.formState.showsInterestCalibration {
      interestCalibrationSection
    }

    submitSection
  }

  // MARK: - School Section

  @ViewBuilder
  private var schoolSection: some View {
    Section {
      Picker("School", selection: $viewModel.formState.schoolId) {
        Text("Select a school").tag("")
        ForEach(viewModel.schools) { school in
          Text(school.name).tag(school.id)
        }
      }
      .accessibilityLabel(String(localized: "School picker"))
      .accessibilityHint("Required. Select the school for this interaction")
      .onChange(of: viewModel.formState.schoolId) { _, _ in
        viewModel.onSchoolChange()
      }

      Button("School not listed? Add it") {
        viewModel.showAddSchoolSheet = true
      }
      .accessibilityLabel(String(localized: "Add a school not in the list"))
    } header: {
      HStack {
        Text("School")
        Text("*").foregroundStyle(Color.errorRed)
      }
    }
  }

  // MARK: - Coach Section

  @ViewBuilder
  private var coachSection: some View {
    Section("Coach (optional)") {
      Picker("Coach", selection: $viewModel.formState.coachId) {
        Text("No coach selected").tag(nil as String?)

        if !viewModel.schoolCoaches.isEmpty {
          ForEach(viewModel.schoolCoaches) { coach in
            Text("\(coach.firstName) \(coach.lastName) - \(coach.role.displayName)")
              .tag(coach.id as String?)
          }
        }

        Divider()
        Text("Other coach (not listed)").tag("other" as String?)
        Text("+ Add new coach").tag("add_new" as String?)
      }
      .accessibilityLabel(String(localized: "Coach picker"))
      .accessibilityHint("Optional. Select a coach or add a new one")
      .disabled(viewModel.formState.schoolId.isEmpty)
      .onChange(of: viewModel.formState.coachId) { _, newValue in
        if newValue == "other" {
          viewModel.formState.coachId = nil
          viewModel.showOtherCoachSheet = true
        } else if newValue == "add_new" {
          viewModel.formState.coachId = nil
          viewModel.showAddCoachSheet = true
        }
      }
    }
  }

  // MARK: - Type Section

  @ViewBuilder
  private var interactionTypeSection: some View {
    Section {
      Picker("Type", selection: $viewModel.formState.type) {
        Text("Select type").tag(nil as InteractionType?)

        ForEach(InteractionType.selectableCases, id: \.self) { type in
          Label(type.displayName, systemImage: type.iconName)
            .tag(type as InteractionType?)
        }
      }
      .accessibilityLabel(String(localized: "Interaction type picker"))
      .accessibilityHint("Required. Select the type of interaction")
    } header: {
      HStack {
        Text("Type")
        Text("*").foregroundStyle(Color.errorRed)
      }
    }
  }

  // MARK: - Direction Section

  @ViewBuilder
  private var directionSection: some View {
    Section {
      Picker("Direction", selection: $viewModel.formState.direction) {
        ForEach(Direction.selectableCases, id: \.self) { direction in
          VStack(alignment: .leading) {
            Text(direction.displayName)
            Text(direction.subtitle)
              .font(.brand(.caption))
              .foregroundStyle(.secondary)
          }
          .tag(direction)
        }
      }
      .pickerStyle(.segmented)
      .accessibilityLabel(String(localized: "Direction picker"))
      .accessibilityHint("Select outbound (we initiated) or inbound (they initiated)")
      .onChange(of: viewModel.formState.direction) { _, _ in
        viewModel.onDirectionOrSentimentChange()
      }
    } header: {
      HStack {
        Text("Direction")
        Text("*").foregroundStyle(Color.errorRed)
      }
    }
  }

  // MARK: - Date/Time Section

  @ViewBuilder
  private var dateTimeSection: some View {
    Section("Date & time") {
      DatePicker(
        "Occurred at",
        selection: $viewModel.formState.occurredAt,
        displayedComponents: [.date, .hourAndMinute]
      )
      .accessibilityLabel(String(localized: "Date and time picker"))
      .accessibilityHint("When this interaction occurred")
    }
  }

  // MARK: - Details Section

  @ViewBuilder
  private var detailsSection: some View {
    Section("Details (optional)") {
      TextField("Subject", text: $viewModel.formState.subject, axis: .vertical)
        .lineLimit(2...4)
        .submitLabel(.next)
        .focused($focusedField, equals: "subject")
        .onSubmit { focusedField = "content" }
        .accessibilityLabel(String(localized: "Subject field"))
        .accessibilityHint("Optional. Email subject, call topic, etc. Max 500 characters")

      if viewModel.formState.subject.count > 450 {
        CharacterCountView(
          currentCount: viewModel.formState.subject.count,
          maxCount: 500
        )
      }

      TextEditor(text: $viewModel.formState.content)
        .frame(minHeight: 100)
        .focused($focusedField, equals: "content")
        .accessibilityLabel(String(localized: "Content field"))
        .accessibilityHint("Optional. Details about the interaction. Max 10,000 characters")

      if viewModel.formState.content.count > 9500 {
        CharacterCountView(
          currentCount: viewModel.formState.content.count,
          maxCount: 10000
        )
      }
    }
  }

  // MARK: - Sentiment Section

  @ViewBuilder
  private var sentimentSection: some View {
    Section("Sentiment (optional)") {
      Picker("How was this interaction?", selection: $viewModel.formState.sentiment) {
        Text("Not set").tag(nil as Sentiment?)

        ForEach(Sentiment.selectableCases, id: \.self) { sentiment in
          Text(sentiment.displayName).tag(sentiment as Sentiment?)
        }
      }
      .accessibilityLabel(String(localized: "Sentiment picker"))
      .accessibilityHint("Optional. Rate the tone of this interaction")
      .onChange(of: viewModel.formState.sentiment) { _, _ in
        viewModel.onDirectionOrSentimentChange()
      }
    }
  }

  // MARK: - Interest Calibration Section

  @ViewBuilder
  private var interestCalibrationSection: some View {
    Section {
      VStack(alignment: .leading, spacing: 16) {
        Text("Coach interest level")
          .font(.brand(.headline))

        Text("Answer these questions to gauge the coach's level of interest based on their response.")
          .font(.brand(.caption))
          .foregroundStyle(.secondary)

        ForEach(Array(InterestCalibration.questions.enumerated()), id: \.offset) { index, question in
          Toggle(isOn: Binding(
            get: { viewModel.calibration.answers[index] },
            set: { newValue in
              viewModel.calibration.answers[index] = newValue
              viewModel.onCalibrationAnswerChange()
            }
          )) {
            Text(question)
              .fixedSize(horizontal: false, vertical: true)
          }
          .toggleStyle(.switch)
          .accessibilityLabel(question)
          .accessibilityValue(viewModel.calibration.answers[index] ? "Yes" : "No")
        }

        // Result card
        if viewModel.formState.interestLevel != .notSet {
          InterestResultCard(
            level: viewModel.formState.interestLevel,
            description: InterestCalibration().resultDescription
          )
        }
      }
    } header: {
      Text("Interest calibration")
    }
  }

  // MARK: - Submit Section

  @ViewBuilder
  private var submitSection: some View {
    Section {
      Button(action: {
        Task {
          let success = await viewModel.submitInteraction()
          if success {
            hapticSuccessTrigger += 1
            onLogged(viewModel.contactedAdvanceMessage)
            dismiss()
          } else {
            hapticErrorTrigger += 1
          }
        }
      }) {
        HStack {
          Spacer()
          if viewModel.isSubmitting {
            ProgressView()
              .progressViewStyle(.circular)
          }
          Text(viewModel.submitButtonTitle)
          Spacer()
        }
      }
      .disabled(!viewModel.canSubmit)
      .buttonStyle(.borderedProminent)
      .accessibilityLabel(viewModel.submitButtonTitle)
      .accessibilityHint(viewModel.canSubmit ? "Submit this interaction" : "Cannot submit. Fill in required fields")

      Button("Cancel") {
        dismiss()
      }
      .buttonStyle(.bordered)
      .disabled(viewModel.isSubmitting)
    }
  }
}
