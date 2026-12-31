import SwiftUI

/// Will they be there, who said so, and when it was checked.
struct AttendanceFields: View {
  @Binding var draft: AttendanceDraft

  var body: some View {
    Picker("Will they be there?", selection: $draft.attendance) {
      ForEach(SchoolAttendance.allCases) { Text(verbatim: $0.label).tag($0) }
    }
    .pickerStyle(.navigationLink)
    VStack(alignment: .leading, spacing: 4) {
      Text("Where did you hear? (optional)").font(.brand(.subheadline)).accessibilityHidden(true)
      TextField("Organizer, event page, flyer", text: $draft.source, axis: .vertical)
        .accessibilityLabel("Where did you hear? (optional)")
        .onChange(of: draft.source) { _, source in
          if source.count > AttendanceDraft.sourceMax { draft.source = String(source.prefix(AttendanceDraft.sourceMax)) }
        }
    }
    Toggle("Add the date you checked", isOn: Binding(
      get: { draft.checkedOn != nil }, set: { draft.checkedOn = $0 ? .now : nil }))
    if let checkedOn = draft.checkedOn {
      DatePicker(
        "Date you checked", selection: Binding(get: { checkedOn }, set: { draft.checkedOn = $0 }),
        displayedComponents: .date)
    }
  }
}

/// Changes what the family knows about one school's attendance.
struct AttendanceSheet: View {
  let row: EventSchool
  @Bindable var list: EventSchoolsViewModel
  @State private var draft: AttendanceDraft
  @State private var writeGate = WriteGate()
  @Environment(\.dismiss) private var dismiss

  init(row: EventSchool, list: EventSchoolsViewModel) {
    self.row = row
    self.list = list
    _draft = State(initialValue: AttendanceDraft(row))
  }

  var body: some View {
    NavigationStack {
      Form {
        Section { AttendanceFields(draft: $draft) } header: { Text(verbatim: row.name) }
      }
      .disabled(list.isSaving)
      .navigationTitle("Update attendance")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(list.isSaving) }
        ToolbarItem(placement: .confirmationAction) {
          Button("Save") {
            Task { if await list.saveAttendance(draft, for: row, gate: writeGate) { dismiss() } }
          }
          .disabled(list.isSaving)
        }
      }
      .interactiveDismissDisabled(list.isSaving)
      .writeGated(by: writeGate)
      .errorAlert($list.problem)
    }
    .tint(Color.accentPrimary)
  }
}

/// Adds schools one after another, and stays open until the family is done.
struct AddEventSchoolSheet: View {
  @State private var viewModel: AddEventSchoolViewModel
  @AccessibilityFocusState private var isQuestionFocused: Bool
  @Environment(\.dismiss) private var dismiss

  init(viewModel: AddEventSchoolViewModel) { _viewModel = State(initialValue: viewModel) }

  var body: some View {
    @Bindable var list = viewModel.list
    NavigationStack {
      Form {
        Section {
          TextField("School name", text: $viewModel.query)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.words)
          status
        }
        if let sameSchool = viewModel.sameSchool { question(sameSchool) } else { choices }
        Section { AttendanceFields(draft: $viewModel.draft) } header: { Text("About the schools you add") }
      }
      .disabled(list.isSaving)
      .navigationTitle("Add schools")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.disabled(list.isSaving) }
      }
      .interactiveDismissDisabled(list.isSaving)
      .writeGated(by: viewModel.writeGate)
      .errorAlert($list.problem)
      .task(id: viewModel.typed) { await viewModel.search() }
      .onChange(of: viewModel.typed) { viewModel.sameSchool = nil }
      .onChange(of: viewModel.sameSchool) { _, sameSchool in
        if sameSchool != nil { isQuestionFocused = true }
      }
      .onChange(of: viewModel.notice) { _, notice in
        if let notice { AccessibilityNotification.Announcement(notice).post() }
      }
    }
    .tint(Color.accentPrimary)
  }

  @ViewBuilder
  private var status: some View {
    if let notice = viewModel.notice {
      Text(verbatim: notice)
    } else if viewModel.isTypedListed {
      Text("\(viewModel.typed) is already on this event's list")
    } else if viewModel.isSearching {
      Text("Searching colleges\u{2026}").foregroundStyle(.secondary)
    } else if viewModel.didSearchFail {
      Text("Couldn't search colleges right now. You can still add the name you typed.")
    }
  }

  @ViewBuilder
  private var choices: some View {
    let saved = viewModel.savedMatches
    let shown = AddEventSchoolViewModel.savedShown
    if !saved.isEmpty {
      Section("From your school list") {
        ForEach(saved.prefix(shown)) { school in
          option(school.name) { await viewModel.choose(school) }
        }
        if saved.count > shown {
          Text("Type a name to see the other \(saved.count - shown).").foregroundStyle(.secondary)
        }
      }
    }
    if !viewModel.collegeMatches.isEmpty {
      Section("Other colleges") {
        ForEach(viewModel.collegeMatches) { college in
          option(college.name, detail: college.location) { await viewModel.choose(college) }
        }
      }
    }
    if viewModel.canAddTyped {
      Section {
        Button("Add \u{201C}\(viewModel.typed)\u{201D} as typed") { Task { await viewModel.addName(viewModel.typed) } }
          .frame(minHeight: 44)
      }
    }
  }

  private func question(_ same: AddEventSchoolViewModel.SameSchool) -> some View {
    Section {
      Text("\(same.college) has the same website as \(same.saved.name), which is on your school list. Is it the same school?")
        .accessibilityFocused($isQuestionFocused)
      Button("Yes, same school") { Task { await viewModel.choose(same.saved) } }.frame(minHeight: 44)
      Button("No, add \(same.college)") { Task { await viewModel.addName(same.college) } }.frame(minHeight: 44)
    }
  }

  private func option(_ name: String, detail: String? = nil, add: @escaping () async -> Void) -> some View {
    Button { Task { await add() } } label: {
      VStack(alignment: .leading, spacing: 2) {
        Text(verbatim: name).foregroundStyle(Color.primary)
        if let detail { Text(verbatim: detail).font(.brand(.subheadline)).foregroundStyle(.secondary) }
      }
      .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }
    .accessibilityHint("Adds this school to the event")
  }
}
