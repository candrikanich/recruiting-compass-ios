import SwiftUI

/// Opens the event's school list from a camp, showcase or tournament.
struct EventSchoolsLinkSection: View {
  let event: FullEvent

  var body: some View {
    Section {
      Text("List the colleges that might be there, then choose which ones to contact before you go.")
        .font(.brand(.subheadline))
        .foregroundStyle(.secondary)
      NavigationLink("Choose your schools") { EventSchoolsView(event: event) }
        .frame(minHeight: 44)
    } header: {
      Text("Schools at this event")
    }
  }
}

/// The colleges at one event: whether each is confirmed, and which to contact. Mirrors web `pages/events/[id]/outreach.vue`.
struct EventSchoolsView: View {
  @State private var viewModel: EventSchoolsViewModel
  @State private var writeGate = WriteGate()
  @State private var isAdding = false
  @State private var editing: EventSchool?
  @State private var removing: EventSchool?
  @State private var isAskingToRemove = false
  @State private var writing: QuickCommunicationContext?
  @State private var addingCoachTo: EventSchool?
  private let colleges: any CollegeScorecardManaging

  init(event: FullEvent) {
    self.init(
      viewModel: EventSchoolsViewModel(
        event: event, service: EventSchoolsServiceImpl(),
        schoolsService: SchoolsRepositoryImpl(supabaseManager: .shared), ncaaDatabase: NcaaDatabase.shared,
        userId: AuthManager.shared.user?.id),
      colleges: CollegeScorecardService())
  }

  init(viewModel: EventSchoolsViewModel, colleges: any CollegeScorecardManaging) {
    _viewModel = State(initialValue: viewModel)
    self.colleges = colleges
  }

  var body: some View {
    List { content }
      .listStyle(.insetGrouped)
      .navigationTitle("Schools at this event")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        if viewModel.state == .ready {
          ToolbarItem(placement: .primaryAction) {
            Button("Add schools") { openAdd() }
          }
        }
      }
      .tint(Color.accentPrimary)
      .writeGated(by: writeGate)
      .task { await loadAll() }
      .refreshable { await loadAll() }
      .sheet(isPresented: $isAdding) {
        AddEventSchoolSheet(viewModel: AddEventSchoolViewModel(list: viewModel, colleges: colleges))
      }
      .sheet(item: $editing) { AttendanceSheet(row: $0, list: viewModel) }
      .sheet(item: $writing) { QuickCommunicationView(context: $0) }
      .sheet(item: $addingCoachTo) { row in
        NavigationStack {
          AddCoachView(
            coachesService: CoachesServiceImpl(supabaseManager: .shared), familyUnitId: viewModel.event.familyUnitId,
            userId: viewModel.userId ?? "", navigationPath: .constant(NavigationPath()), preselectedSchoolId: row.schoolId,
            onSaved: { _ in Task { await viewModel.loadCoaches() } })
        }
      }
      .errorAlert($viewModel.problem, when: !isAdding && editing == nil)
      .confirmationDialog(
        "Remove \(removing?.name ?? "")?", isPresented: $isAskingToRemove, titleVisibility: .visible, presenting: removing
      ) { row in
        Button("Remove school", role: .destructive) { Task { await remove(row) } }
        Button("Cancel", role: .cancel) {}
      } message: { row in
        Text(row.schoolId == nil
          ? "This takes it off this event."
          : "This takes it off this event only. It stays on your school list.")
      }
  }

  @ViewBuilder
  private var content: some View {
    switch viewModel.state {
    case .loading:
      ProgressView().frame(maxWidth: .infinity).accessibilityLabel("Loading this event's schools")
    case .failed:
      Section {
        Text("Couldn't load the schools for this event. Check your connection and try again.")
          .foregroundStyle(Color.errorRed)
        Button("Try again") { Task { await viewModel.load() } }.frame(minHeight: 44)
      }
    case .ready where viewModel.rows.isEmpty:
      Section {
        Text("The colleges at this event will show up here").font(.brand(.headline))
        Text(
          """
          Look for a list on the event's website or flyer, or ask the organizer. \
          Then add each school, even if you're not sure it's coming.
          """)
        Button("Add schools") { openAdd() }.frame(minHeight: 44)
      }
    case .ready:
      Section {
        Text("Choosing Contact also adds a school to your school list, so you can save its coaches.")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        if viewModel.hasSchoolToContact { writingNote }
      }
      ForEach(viewModel.rows, content: section)
    }
  }

  private func section(_ row: EventSchool) -> some View {
    Section {
      if let school = row.school {
        NavigationLink { SchoolDetailView(schoolId: school.id) } label: { title(row) }
      } else {
        title(row)
      }
      // Side by side when they fit, stacked at large text sizes.
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 8) { priorities(row) }
        VStack(alignment: .leading, spacing: 8) { priorities(row) }
      }
      .buttonStyle(.bordered)
      .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
      if viewModel.isToContact(row) && !viewModel.hasStarted {
        EventCoachesToWrite(row: row, viewModel: viewModel, onWrite: write, onAdd: addCoach)
      }
      Button("Update attendance") { if !writeGate.blocksWrite() { editing = row } }
        .frame(minHeight: 44)
        .accessibilityLabel("Update attendance for \(row.name)")
      Button("Remove", role: .destructive) {
        guard !writeGate.blocksWrite() else { return }
        removing = row
        isAskingToRemove = true
      }
      .frame(minHeight: 44)
      .accessibilityLabel("Remove \(row.name)")
    }
    .disabled(viewModel.isSaving)
  }

  @ViewBuilder
  private var writingNote: some View {
    Group {
      if viewModel.hasStarted {
        Text("This event has started, so you can't write ahead from here anymore. You can still message a coach from their page.")
      } else if !viewModel.event.registered {
        Text(
          """
          You haven't marked yourself registered for this event. These messages say you'll be there, \
          so write once you know you're going.
          """)
      }
    }
    .font(.brand(.subheadline))
    .foregroundStyle(.secondary)
  }

  private func title(_ row: EventSchool) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(verbatim: row.name).font(.brand(.body, weight: .medium))
      Text(verbatim: row.summary).font(.brand(.subheadline)).foregroundStyle(.secondary)
    }
    .fixedSize(horizontal: false, vertical: true)
    .accessibilityElement(children: .combine)
  }

  private func priorities(_ row: EventSchool) -> some View {
    ForEach(SchoolPriority.allCases) { priority in
      let isChosen = row.priority == priority
      Button { Task { await choose(isChosen ? nil : priority, for: row) } } label: {
        HStack(spacing: 6) {
          if isChosen { Image(systemName: "checkmark") }
          Text(verbatim: priority.label)
        }
        .font(.brand(.subheadline, weight: .semibold))
        .frame(minHeight: 32)
      }
      .foregroundStyle(isChosen ? Color.accentPrimary : Color.primary)
      .accessibilityLabel("\(priority.label): \(row.name)")
      .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
  }

  private func loadAll() async {
    async let schools: Void = viewModel.load()
    async let coaches: Void = viewModel.loadCoaches()
    _ = await (schools, coaches)
  }

  private func write(_ coach: Coach, _ row: EventSchool) {
    if !writeGate.blocksWrite() { writing = viewModel.message(to: coach, at: row) }
  }

  private func addCoach(_ row: EventSchool) {
    if !writeGate.blocksWrite() { addingCoachTo = row }
  }

  private func openAdd() {
    if !writeGate.blocksWrite() { isAdding = true }
  }

  private func choose(_ priority: SchoolPriority?, for row: EventSchool) async {
    _ = await viewModel.setPriority(priority, for: row, gate: writeGate)
  }

  private func remove(_ row: EventSchool) async {
    if await viewModel.remove(row, gate: writeGate) {
      AccessibilityNotification.Announcement(String(localized: "\(row.name) removed")).post()
    }
  }
}
