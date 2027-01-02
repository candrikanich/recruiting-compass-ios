import SwiftUI

struct EditEventSheet: View {
  @Binding var editData: EditEventData
  /// The family's saved schools by id. Nil while they aren't loaded, so an empty list always means none.
  var schoolNames: [String: String]?
  /// The school the event already has. Saving can change it but can't clear it.
  var savedSchoolId: String?
  let isSaving: Bool
  let onSave: () -> Void
  let onCancel: () -> Void

  @State private var periodNote = PeriodNoteViewModel()

  var body: some View {
    NavigationStack {
      Form {
        basicInfoSection
        schoolSection
        dateTimeSection
        periodNoteSection
        locationSection
        detailsSection
        statusSection
        performanceSection
      }
      .navigationTitle("Edit event")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel", action: onCancel)
            .disabled(isSaving)
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Save", action: onSave)
            .fontWeight(.semibold)
            .disabled(isSaving || editData.name.trimmingCharacters(in: .whitespaces).isEmpty)
        }
      }
      .interactiveDismissDisabled(isSaving)
      .announcesNextDayEnd(editData.rolledEndDay)
      .loadsPeriodNote(periodNote, schoolId: editData.schoolId)
    }
  }

  // MARK: - Sections

  @ViewBuilder
  private var periodNoteSection: some View {
    if let note = periodNote.eventNote(
      schoolId: editData.schoolId, type: editData.type, start: editData.startDate, end: editData.endDate) {
      Section {
        PeriodNoteBanner(text: note)
          .listRowInsets(EdgeInsets())
      }
    }
  }

  @ViewBuilder
  private var basicInfoSection: some View {
    Section {
      TextField("Event name", text: $editData.name)
        .accessibilityLabel(String(localized: "Event name, required"))

      Picker("Type", selection: Binding(
        get: { editData.type ?? .showcase },
        set: { editData.type = $0 }
      )) {
        ForEach(EventType.allCases, id: \.self) { type in
          Text(type.displayName).tag(type)
        }
      }
      .accessibilityLabel(String(localized: "Event type"))
    } header: {
      Text("Basic info")
    }
  }

  private var schoolChoices: [(id: String, name: String)] {
    var names = schoolNames ?? [:]
    if let savedSchoolId, names[savedSchoolId] == nil { names[savedSchoolId] = String(localized: "Current school") }
    return names.map { (id: $0.key, name: $0.value) }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }

  @ViewBuilder
  private var schoolSection: some View {
    if schoolNames != nil {
      Section("School") {
        if schoolChoices.isEmpty {
          Text("You haven't saved any schools yet. Add one from Schools, then choose it here.")
            .font(.brand(.subheadline))
            .foregroundStyle(.secondary)
        } else {
          Picker("School", selection: $editData.schoolId) {
            if savedSchoolId == nil { Text("No school").tag(String?.none) }
            ForEach(schoolChoices, id: \.id) { school in
              Text(verbatim: school.name).tag(Optional(school.id))
            }
          }
        }
      }
    }
  }

  @ViewBuilder
  private var dateTimeSection: some View {
    Section {
      TextField("Start date (YYYY-MM-DD)", text: $editData.startDate)
        .accessibilityLabel(String(localized: "Start date"))
      TextField("End date (YYYY-MM-DD)", text: $editData.endDate)
        .accessibilityLabel(String(localized: "End date"))
      TimeToggleRow(title: "Start time", time: $editData.startTime)
      TimeToggleRow(title: "End time", time: $editData.endTime)
      if let day = editData.rolledEndDay {
        NextDayEndNote(day: day)
      }
      TimeToggleRow(title: "Check-in time", time: $editData.checkinTime)
    } header: {
      Text("Date & time")
    }
  }

  @ViewBuilder
  private var locationSection: some View {
    Section {
      TextField("Venue / location name", text: $editData.location)
        .accessibilityLabel(String(localized: "Venue name"))
      TextField("Address", text: $editData.address)
        .accessibilityLabel(String(localized: "Street address"))
      TextField("City", text: $editData.city)
        .accessibilityLabel(String(localized: "City"))
      TextField("State", text: $editData.state)
        .accessibilityLabel(String(localized: "State"))
    } header: {
      Text("Location")
    }
  }

  @ViewBuilder
  private var detailsSection: some View {
    Section {
      TextField("Event URL", text: $editData.url)
        .keyboardType(.URL)
        .textInputAutocapitalization(.never)
        .accessibilityLabel(String(localized: "Event URL"))
      TextField("Description", text: $editData.description, axis: .vertical)
        .lineLimit(3...6)
        .accessibilityLabel(String(localized: "Event description"))

      Picker("Source", selection: Binding(
        get: { editData.eventSource ?? .other },
        set: { editData.eventSource = $0 }
      )) {
        ForEach(EventSource.allCases, id: \.self) { source in
          Text(source.displayName).tag(source)
        }
      }
      .accessibilityLabel(String(localized: "Event source"))

      TextField("Cost", text: $editData.cost)
        .keyboardType(.decimalPad)
        .accessibilityLabel(String(localized: "Event cost"))
    } header: {
      Text("Details")
    }
  }

  @ViewBuilder
  private var statusSection: some View {
    Section {
      Toggle("Registered", isOn: $editData.registered)
        .accessibilityLabel(String(localized: "Registered for event"))
      Toggle("Attended", isOn: $editData.attended)
        .accessibilityLabel(String(localized: "Attended event"))
    } header: {
      Text("Status")
    }
  }

  @ViewBuilder
  private var performanceSection: some View {
    Section {
      TextField("Performance notes", text: $editData.performanceNotes, axis: .vertical)
        .lineLimit(3...6)
        .accessibilityLabel(String(localized: "Performance notes"))
    } header: {
      Text("Performance")
    }
  }
}

/// Optional time of day: toggle on shows an hour-and-minute picker (like Create Event); off clears the time.
private struct TimeToggleRow: View {
  let title: LocalizedStringKey
  @Binding var time: String

  var body: some View {
    Toggle(title, isOn: Binding(
      get: { !time.isEmpty },
      set: { time = $0 ? TimeOfDay.string(from: .now) : "" }
    ))
    .frame(minHeight: 44)

    if !time.isEmpty {
      DatePicker(
        title,
        selection: Binding(
          get: { TimeOfDay.pickerDate(from: time) ?? .now },
          set: { time = TimeOfDay.string(from: $0) }
        ),
        displayedComponents: .hourAndMinute
      )
      .accessibilityLabel(title)
    }
  }
}
