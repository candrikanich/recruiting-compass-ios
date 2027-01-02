#if DEBUG
import SwiftUI

/// Debug-only launch target (`--forms-gallery`): the real add forms with no family loaded, so nothing reaches the
/// backend and every save is refused on the device. Compiled out of Release.
struct FormsGalleryApp: App {
  @State private var isAddingSchool = false
  @State private var coach = CoachFormState()
  @State private var coachErrors = CoachFormErrors.empty

  var body: some Scene {
    WindowGroup {
      NavigationStack {
        List {
          NavigationLink("Event") {
            CreateEventView(
              eventsService: EventsServiceImpl(supabaseManager: .shared), userId: "u1", familyUnitId: "",
              onEventCreated: { _ in })
          }
          NavigationLink("Late event") { lateEvent }
          NavigationLink("Edit late event") { EditLateEvent() }
          Button("School") { isAddingSchool = true }
          NavigationLink("Coach") { coachForm }
        }
        .navigationTitle("Forms")
      }
      .sheet(isPresented: $isAddingSchool) {
        NavigationStack {
          AddSchoolView(
            schoolsService: SchoolsServiceImpl(supabaseManager: .shared), familyUnitId: nil, userId: "u1",
            onSaved: { _ in })
        }
      }
      .environment(AuthManager.shared)
      .environment(FamilyManager.shared)
    }
  }

  /// A made-up event from 11:30 PM to 12:30 AM, so no test has to spin a time wheel.
  @ViewBuilder
  private var lateEvent: some View {
    CreateEventView(
      viewModel: CreateEventViewModel(
        eventsService: EventsServiceImpl(supabaseManager: .shared), userId: "u1", familyUnitId: "",
        draft: EventDraft(data: Self.lateData)),
      onEventCreated: { _ in })
  }

  private static var lateData: CreateEventData {
    var data = CreateEventData()
    data.type = .showcase
    data.name = "Example night showcase"
    data.startDate = DateFormatting.parseDateOnly("2027-05-07")
    data.endDate = data.startDate
    data.startTime = TimeOfDay.pickerDate(from: "23:30")
    data.endTime = TimeOfDay.pickerDate(from: "00:30")
    return data
  }

  @ViewBuilder
  private var coachForm: some View {
    Form {
      CoachFormView(
        formState: $coach, formErrors: $coachErrors, isDisabled: false,
        onValidateField: { _, _ in }, onValidateRole: { _ in })
      Button("Refuse the Instagram handle") { coachErrors.instagramHandle = "Invalid Instagram handle" }
    }
    .navigationTitle("Add coach")
  }
}

private struct EditLateEvent: View {
  @State private var data: EditEventData = {
    var data = EditEventData()
    data.name = "Example night showcase"
    data.startDate = "2027-05-07"
    data.endDate = "2027-05-07"
    data.startTime = "23:30"
    data.endTime = "00:30"
    return data
  }()

  var body: some View {
    EditEventSheet(editData: $data, isSaving: false, onSave: {}, onCancel: {})
  }
}
#endif
