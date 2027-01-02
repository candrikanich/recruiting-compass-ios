import SwiftUI

/// "Who recruits your area?": choose or add the coach, with how and when the athlete found out.
struct AreaCoachSheet: View {
  let schoolId: String
  let saved: SavedAreaCoach?
  let model: AreaCoachViewModel
  /// Starts on this coach, when the athlete came from one.
  var initialCoachId: String?
  let familyUnitId: String?
  let userId: String?
  let onSaved: (School, Coach) -> Void

  @Environment(\.dismiss) private var dismiss
  @State private var coaches: [Coach]
  @State private var coachId: String?
  @State private var source: AreaCoachSource?
  @State private var knowsDate = true
  @State private var date = Date()
  @State private var isAdding = false
  @State private var needsCoach = false
  @State private var coachesFailed = false

  init(
    schoolId: String, saved: SavedAreaCoach?, coaches: [Coach], model: AreaCoachViewModel,
    initialCoachId: String? = nil, familyUnitId: String?, userId: String?,
    onSaved: @escaping (School, Coach) -> Void
  ) {
    self.schoolId = schoolId
    self.saved = saved
    self.model = model
    self.initialCoachId = initialCoachId
    self.familyUnitId = familyUnitId
    self.userId = userId
    self.onSaved = onSaved
    _coaches = State(initialValue: coaches)
    _coachId = State(initialValue: initialCoachId ?? saved?.coachId)
  }

  var body: some View {
    NavigationStack {
      Form {
        coachSection
        Section {
          Picker("How did you find out? (optional)", selection: $source) {
            Text("Choose one").tag(AreaCoachSource?.none)
            ForEach(AreaCoachSource.allCases, id: \.self) { source in
              Text(source.label).tag(AreaCoachSource?.some(source))
            }
          }
          .accessibilityIdentifier("areaCoachSource")
          Toggle("Add when you found out (optional)", isOn: $knowsDate)
          if knowsDate {
            DatePicker("When did you find out?", selection: $date, in: ...Date(), displayedComponents: .date)
          }
        }
        if let failure = model.failure {
          Section {
            Text(failure)
              .font(.brand(.subheadline, weight: .medium))
              .foregroundStyle(Color.errorRed)
              .accessibilityIdentifier("areaCoachSaveError")
          }
        }
      }
      .navigationTitle("Who recruits your area?")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }.disabled(model.isSaving)
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Save coach") { Task { await save() } }
            .disabled(model.isSaving)
            .accessibilityIdentifier("areaCoachSheetSave")
        }
      }
      .navigationDestination(isPresented: $isAdding) { addCoach }
    }
    .interactiveDismissDisabled(model.isSaving)
    .onAppear {
      model.failure = nil
      fillAnswer()
    }
    .task { await loadCoaches() }
    .onChange(of: coachId) { before, now in
      needsCoach = false
      if let saved, before == saved.coachId || now == saved.coachId { fillAnswer() }
    }
  }

  @ViewBuilder
  private var coachSection: some View {
    Section {
      ForEach(coaches) { coach in
        MessageOptionRow(
          label: "\(coach.fullName) · \(coach.role.displayName)", isOn: coachId == coach.id
        ) { coachId = coach.id }
          .accessibilityIdentifier("areaCoachChoice-\(coach.id)")
      }
      Button("Add a new coach") { isAdding = true }
        .frame(minHeight: 44)
        .disabled(familyUnitId == nil)
        .accessibilityIdentifier("areaCoachAddNew")
    } header: {
      Text(coaches.isEmpty ? "Add the coach" : "Choose the coach")
    } footer: {
      if needsCoach {
        Text("Choose a coach, or add a new one.")
          .font(.brand(.subheadline, weight: .medium))
          .foregroundStyle(Color.errorRed)
      } else if coachesFailed {
        Text("Couldn't load this school's coaches. Close this and try again.")
          .foregroundStyle(Color.errorRed)
      }
    }
  }

  @ViewBuilder
  private var addCoach: some View {
    AddCoachView(
      coachesService: CoachesServiceImpl(supabaseManager: .shared), familyUnitId: familyUnitId,
      userId: userId ?? "", navigationPath: .constant(NavigationPath()), preselectedSchoolId: schoolId,
      onSaved: { coach in
        coaches.removeAll { $0.id == coach.id }
        coaches.append(coach)
        coachId = coach.id
        isAdding = false
      })
  }

  /// The saved answer is about the saved coach, not the one replacing them.
  private func fillAnswer() {
    let isSaved = saved != nil && coachId == saved?.coachId
    source = isSaved ? saved?.source : nil
    let savedDate = saved?.confirmedOn.flatMap(DateFormatting.parseDateOnly)
    knowsDate = !isSaved || savedDate != nil
    date = (isSaved ? savedDate : nil) ?? Date()
  }

  private func loadCoaches() async {
    guard let loaded = await model.coaches(schoolId: schoolId) else {
      coachesFailed = true
      return
    }
    coachesFailed = false
    coaches = loaded + coaches.filter { coach in !loaded.contains { $0.id == coach.id } }
  }

  private func save() async {
    guard let coach = coaches.first(where: { $0.id == coachId }) else {
      needsCoach = true
      AccessibilityNotification.Announcement(String(localized: "Choose a coach, or add a new one.")).post()
      return
    }
    let answer = SavedAreaCoach(
      coachId: coach.id, source: source, confirmedOn: knowsDate ? LocalDateString.today(now: date) : nil)
    guard let school = await model.save(answer, schoolId: schoolId) else {
      if let failure = model.failure { AccessibilityNotification.Announcement(failure).post() }
      return
    }
    onSaved(school, coach)
    dismiss()
  }
}

extension AreaCoachSource {
  var label: LocalizedStringKey {
    switch self {
    case .coachReply: return "A coach told me"
    case .staffPage: return "Staff page"
    case .other: return "Another way"
    }
  }
}
