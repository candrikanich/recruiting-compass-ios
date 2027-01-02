import SwiftUI

struct CreateEventView: View {
  @State private var viewModel: CreateEventViewModel
  @Environment(\.dismiss) private var dismiss
  @State private var showDiscardAlert = false
  /// Set while the sharing tip is up; the screen closes once it's read.
  @State private var eventBehindShareTip: String?
  @Environment(FeatureFlagStore.self) private var flags: FeatureFlagStore?
  @FocusState private var isURLFocused: Bool
  @State private var periodNote = PeriodNoteViewModel()
  @AccessibilityFocusState private var accessibilityField: CreateEventViewModel.FoldedField?

  private let athleteName: String?
  let onEventCreated: (String) -> Void

  init(eventsService: EventsManaging, userId: String, familyUnitId: String, onEventCreated: @escaping (String) -> Void) {
    self.init(
      viewModel: CreateEventViewModel(eventsService: eventsService, userId: userId, familyUnitId: familyUnitId),
      onEventCreated: onEventCreated)
  }

  /// `athleteName` says whose event it is when that isn't the user.
  init(viewModel: CreateEventViewModel, athleteName: String? = nil, onEventCreated: @escaping (String) -> Void) {
    _viewModel = State(initialValue: viewModel)
    self.athleteName = athleteName
    self.onEventCreated = onEventCreated
  }

  // MARK: - Body

  var body: some View {
    ScrollViewReader { proxy in
      VStack(spacing: 0) {
        Form {
          if viewModel.isPrefilled { PrefilledEventNote(athleteName: athleteName) }
          eventInfoSection
          if !viewModel.dateChoices.isEmpty { EventDateChoicesSection(viewModel: viewModel) }
          dateTimeSection
          periodNoteSection
          Section {
            MoreDetailsToggle(
              isExpanded: $viewModel.isShowingMoreDetails,
              hasError: viewModel.firstFoldedError != nil
            )
          }
          if viewModel.isShowingMoreDetails {
            endAndCheckInSection
            locationSection
            eventDetailsSection
            performanceSection
          }
        }
        .accessibilityIdentifier("create-event-form")
        .announcesNextDayEnd(viewModel.rolledEndDay)

        bottomBar(proxy)
      }
    }
    .navigationTitle("Add new event")
    .navigationBarTitleDisplayMode(.inline)
    .writeGated(by: viewModel.writeGate, closesScreen: true)
    .navigationBarBackButtonHidden(true)
    .toolbar {
      ToolbarItem(placement: .topBarLeading) {
        Button {
          if viewModel.hasUnsavedChanges {
            showDiscardAlert = true
          } else {
            dismiss()
          }
        } label: {
          Label("Back", systemImage: "chevron.left")
        }
        .accessibilityLabel(viewModel.isPrefilled ? String(localized: "Back") : String(localized: "Back to events list"))
      }
    }
    .alert("Error", isPresented: $viewModel.isShowingError) {
    } message: {
      Text(viewModel.errorMessage ?? "")
    }
    .alert("Event created", isPresented: isShowingShareTip, presenting: eventBehindShareTip) { eventId in
      Button("Got it") { onEventCreated(eventId) }
    } message: { _ in
      Text(ShareTip.message)
    }
    .alert("Discard changes?", isPresented: $showDiscardAlert) {
      Button("Discard", role: .destructive) { dismiss() }
      Button("Keep editing", role: .cancel) { }
    } message: {
      Text("You have unsaved changes that will be lost.")
    }
    .sheet(isPresented: $viewModel.showOtherSchoolModal) {
      OtherSchoolSheet(
        schoolName: $viewModel.otherSchoolName,
        onContinue: { viewModel.handleOtherSchool() },
        onCancel: {
          viewModel.showOtherSchoolModal = false
          viewModel.otherSchoolName = ""
        }
      )
    }
    .sheet(isPresented: $viewModel.showAddSchoolModal) {
      AddSchoolSheet(
        schoolName: $viewModel.newSchoolName,
        schoolLocation: $viewModel.newSchoolLocation,
        isSaving: viewModel.isSavingSchool,
        onSave: { Task { await viewModel.saveNewSchool() } },
        onCancel: {
          viewModel.showAddSchoolModal = false
          viewModel.newSchoolName = ""
          viewModel.newSchoolLocation = ""
        }
      )
      .errorAlert($viewModel.errorMessage)
    }
    .disabled(viewModel.isSaving)
    .loadsPeriodNote(periodNote, schoolId: viewModel.formData.schoolId)
    .task {
      await viewModel.loadSchools()
    }
  }

  // MARK: - Section 1: Event Info

  @ViewBuilder
  private var eventInfoSection: some View {
    Section {
      Picker("Event type *", selection: $viewModel.formData.type) {
        Text("-- Select a type --").tag(EventType?.none)
        ForEach(EventType.allCases, id: \.self) { type in
          Text(type.displayName).tag(EventType?.some(type))
        }
      }
      .accessibilityLabel(String(localized: "Event type, required field"))
      .accessibilityValue(viewModel.formData.type?.displayName ?? noSelection)
      .accessibilityIdentifier("event-type-picker")
      .overlay(alignment: .bottom) {
        validationMessage(for: "type")
      }

      TextField("Event name *", text: $viewModel.formData.name)
        .accessibilityLabel(String(localized: "Event name, required field"))
        .accessibilityIdentifier("event-name-field")
        .overlay(alignment: .bottom) {
          validationMessage(for: "name")
        }

      schoolPicker
    } header: {
      Text("Event info")
    }
  }

  // MARK: - School Picker

  /// The pickers' custom VoiceOver labels replace the label SwiftUI derives from the selection,
  /// so each one states its current choice as the accessibility value.
  private var noSelection: String { String(localized: "None selected") }

  @ViewBuilder
  private var schoolPicker: some View {
    Picker("School", selection: Binding(
      get: { viewModel.formData.schoolId ?? "none" },
      set: { viewModel.handleSchoolSelection($0) }
    )) {
      Text("-- Select a school --").tag("none")
      ForEach(viewModel.schools) { school in
        Text(school.name).tag(school.id)
      }
      Divider()
      Text("Other (not listed)").tag("other")
      Text("+ Add new school").tag("add_new")
    }
    .accessibilityLabel(String(localized: "School, optional"))
    .accessibilityValue(viewModel.selectedSchoolName ?? noSelection)
    .accessibilityIdentifier("school-picker")
  }

  // MARK: - Section 2: Date & Time

  @ViewBuilder
  private var dateTimeSection: some View {
    Section {
      if let startDate = viewModel.formData.startDate {
        DatePicker(
          "Start date *",
          selection: Binding(get: { startDate }, set: { viewModel.handleStartDateChanged($0) }),
          displayedComponents: .date
        )
        .accessibilityLabel(String(localized: "Start date, required field"))
        .accessibilityIdentifier("start-date-picker")
        .overlay(alignment: .bottom) {
          validationMessage(for: "startDate")
        }
      } else {
        EmptyStartDateRow(onChoose: viewModel.handleStartDateChanged)
      }

      Toggle("Start time", isOn: Binding(
        get: { viewModel.formData.startTime != nil },
        set: { viewModel.handleStartTimeChanged($0 ? .now : nil) }
      ))

      if viewModel.formData.startTime != nil {
        DatePicker(
          "",
          selection: Binding(
            get: { viewModel.formData.startTime ?? .now },
            set: { viewModel.handleStartTimeChanged($0) }
          ),
          displayedComponents: .hourAndMinute
        )
        .labelsHidden()
        .accessibilityIdentifier("start-time-picker")
      }

      if let day = viewModel.rolledEndDay {
        NextDayEndNote(day: day)
      }
    } header: {
      Text("Date & time")
    }
  }

  // MARK: - More details: end and check-in

  @ViewBuilder
  private var endAndCheckInSection: some View {
    Section {
      Toggle("End date", isOn: Binding(
        get: { viewModel.formData.endDate != nil },
        set: { viewModel.formData.endDate = $0 ? (viewModel.formData.startDate ?? .now) : nil }
      ))

      if viewModel.formData.endDate != nil {
        VStack(alignment: .leading, spacing: 4) {
          DatePicker(
            "",
            selection: Binding(
              get: { viewModel.shownEndDate ?? .now },
              set: { viewModel.formData.endDate = $0 }
            ),
            displayedComponents: .date
          )
          .labelsHidden()
          .accessibilityIdentifier("end-date-picker")
          .accessibilityFocused($accessibilityField, equals: .endDate)
          validationMessage(for: "endDate")
        }
        .id(CreateEventViewModel.FoldedField.endDate)
      }

      Toggle("End time", isOn: Binding(
        get: { viewModel.formData.endTime != nil },
        set: { viewModel.formData.endTime = $0 ? .now : nil }
      ))

      if viewModel.formData.endTime != nil {
        DatePicker(
          "",
          selection: Binding(
            get: { viewModel.formData.endTime ?? .now },
            set: { viewModel.formData.endTime = $0 }
          ),
          displayedComponents: .hourAndMinute
        )
        .labelsHidden()
        .accessibilityIdentifier("end-time-picker")
      }

      Toggle("Check-in time", isOn: Binding(
        get: { viewModel.formData.checkinTime != nil },
        set: { viewModel.formData.checkinTime = $0 ? .now : nil }
      ))

      if viewModel.formData.checkinTime != nil {
        DatePicker(
          "",
          selection: Binding(
            get: { viewModel.formData.checkinTime ?? .now },
            set: { viewModel.formData.checkinTime = $0 }
          ),
          displayedComponents: .hourAndMinute
        )
        .labelsHidden()
        .accessibilityIdentifier("checkin-time-picker")
      }
    } header: {
      Text("End and check-in")
    }
  }

  // MARK: - More details: location

  @ViewBuilder
  private var locationSection: some View {
    Section {
      TextField("Street address", text: $viewModel.formData.address)
        .accessibilityLabel(String(localized: "Street address"))
        .accessibilityIdentifier("event-address-field")

      TextField("City", text: $viewModel.formData.city)
        .accessibilityLabel(String(localized: "City"))
        .accessibilityIdentifier("event-city-field")

      TextField("State (e.g., GA)", text: $viewModel.formData.state)
        .textInputAutocapitalization(.characters)
        .accessibilityLabel(String(localized: "State abbreviation"))
        .accessibilityIdentifier("event-state-field")
        .onChange(of: viewModel.formData.state) {
          if viewModel.formData.state.count > 2 {
            viewModel.formData.state = String(viewModel.formData.state.prefix(2))
          }
        }

      if viewModel.showGetDirections {
        Button {
          if let url = viewModel.getDirectionsURL() {
            UIApplication.shared.open(url)
          }
        } label: {
          Label("Get directions", systemImage: "map")
        }
        .accessibilityLabel(String(localized: "Get directions to event location"))
        .accessibilityHint("Opens Apple Maps with the event address")
        .accessibilityIdentifier("get-directions-button")
      }
    } header: {
      Text("Location")
    }
  }

  // MARK: - More details: event details

  @ViewBuilder
  private var eventDetailsSection: some View {
    Section {
      Picker("Event source", selection: $viewModel.formData.eventSource) {
        Text("-- Select source --").tag(EventSource?.none)
        ForEach(EventSource.allCases, id: \.self) { source in
          Text(source.displayName).tag(EventSource?.some(source))
        }
      }
      .accessibilityLabel(String(localized: "Event source, optional"))
      .accessibilityValue(viewModel.formData.eventSource?.displayName ?? noSelection)

      HStack {
        Text("$")
          .accessibilityHidden(true)
        TextField("Cost", text: $viewModel.formData.cost)
          .keyboardType(.decimalPad)
          .accessibilityLabel(String(localized: "Event cost in dollars"))
      }

      VStack(alignment: .leading, spacing: 4) {
        TextField("Event URL", text: $viewModel.formData.url)
          .keyboardType(.URL)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
          .accessibilityLabel(String(localized: "Event URL"))
          .accessibilityIdentifier("event-url-field")
          .focused($isURLFocused)
          .accessibilityFocused($accessibilityField, equals: .url)
        validationMessage(for: "url")
      }
      .id(CreateEventViewModel.FoldedField.url)

      TextField("Event description", text: $viewModel.formData.description, axis: .vertical)
        .lineLimit(3...6)
        .accessibilityLabel(String(localized: "Event description"))

      Toggle("Registered", isOn: $viewModel.formData.registered)
        .accessibilityLabel(String(localized: "Registered for event"))

      Toggle("Attended", isOn: $viewModel.formData.attended)
        .accessibilityLabel(String(localized: "Attended event"))
    } header: {
      Text("Event details")
    }
  }

  // MARK: - More details: performance

  @ViewBuilder
  private var performanceSection: some View {
    Section {
      TextField("Performance notes", text: $viewModel.formData.performanceNotes, axis: .vertical)
        .lineLimit(4...8)
        .accessibilityLabel(String(localized: "Performance notes"))
    } header: {
      Text("Performance")
    }
  }

  // MARK: - Bottom Bar

  @ViewBuilder
  private func bottomBar(_ proxy: ScrollViewProxy) -> some View {
    VStack(spacing: 12) {
      Button {
        Task {
          if let eventId = await viewModel.createEvent() {
            finish(eventId)
          } else {
            moveToFoldedError(proxy)
          }
        }
      } label: {
        Group {
          if viewModel.isSaving {
            HStack(spacing: 8) {
              ProgressView()
                .tint(.white)
                .accessibilityHidden(true)
              Text("Creating...")
            }
          } else {
            Text("Create event")
          }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
      }
      .buttonStyle(.borderedProminent)
      .disabled(viewModel.isSubmitDisabled)
      .accessibilityLabel(viewModel.isSaving ? String(localized: "Creating event") : String(localized: "Create event"))
      .accessibilityHint(viewModel.submitHint ?? String(localized: "Saves the event"))
      .accessibilityIdentifier("create-event-button")

      if let hint = viewModel.submitHint {
        Text(hint)
          .font(.brand(.footnote))
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)
          .accessibilityIdentifier("create-event-required-hint")
      }

      Button {
        if viewModel.hasUnsavedChanges {
          showDiscardAlert = true
        } else {
          dismiss()
        }
      } label: {
        Text("Cancel")
          .frame(maxWidth: .infinity)
          .padding(.vertical, 12)
      }
      .buttonStyle(.bordered)
      .accessibilityLabel(viewModel.isPrefilled ? String(localized: "Cancel") : String(localized: "Cancel and return to events"))
      .accessibilityIdentifier("cancel-button")
    }
    .padding()
    .background(.bar)
  }
}

// MARK: - Helpers

private extension CreateEventView {
  var isShowingShareTip: Binding<Bool> {
    Binding(get: { eventBehindShareTip != nil }, set: { if !$0 { eventBehindShareTip = nil } })
  }

  func finish(_ eventId: String) {
    let canShare = SharedItemsInbox.shared.isShipped && flags.isEnabled(.shareInbox)
    if canShare, !viewModel.isPrefilled, ShareTip.claim(eventLink: viewModel.formData.url) {
      eventBehindShareTip = eventId
    } else {
      onEventCreated(eventId)
    }
  }

  func moveToFoldedError(_ proxy: ScrollViewProxy) {
    guard let field = viewModel.firstFoldedError else { return }
    MoreDetailsToggle.afterUnfolding {
      // Form rows are built as they scroll in, so the field has to be on screen before it can take focus.
      proxy.scrollTo(field, anchor: .center)
      MoreDetailsToggle.afterUnfolding {
        accessibilityField = field
        isURLFocused = field == .url
      }
    }
    // The keyboard takes half the form as it arrives, which can cover the message under the field.
    Task { @MainActor in
      try? await Task.sleep(for: .milliseconds(900))
      withAnimation { proxy.scrollTo(field, anchor: .center) }
    }
  }

  @ViewBuilder
  func validationMessage(for field: String) -> some View {
    if let message = viewModel.validationErrors[field] {
      Text(message)
        .font(.brand(.caption))
        .foregroundStyle(Color.errorRed)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityLabel(String(localized: "Error: \(message)"))
    }
  }
}

private extension CreateEventView {
  // MARK: - Recruiting period note

  @ViewBuilder
  private var periodNoteSection: some View {
    if let note = periodNote.eventNote(
      schoolId: viewModel.formData.schoolId, type: viewModel.formData.type,
      start: viewModel.formData.startDate.map { RecruitingCalendar.localDay(of: $0) },
      end: viewModel.formData.endDate.map { RecruitingCalendar.localDay(of: $0) }) {
      Section {
        PeriodNoteBanner(text: note)
          .listRowInsets(EdgeInsets())
      }
    }
  }
}
