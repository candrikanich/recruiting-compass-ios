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
#endif
