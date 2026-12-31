import SwiftUI

/// Who was at the event, from any school on it, and the meetings logged with them. Mirrors web `EventCoaches.vue`.
struct CoachesPresentSection: View {
  let event: FullEvent
  let viewModel: EventDetailViewModel
  var isFocused: AccessibilityFocusState<Bool>.Binding
  /// Where a step's link scrolls to.
  static let anchor = "coachesPresent"

  var body: some View {
    Section {
      note("Add the coaches you meet, then log what you talked about.")
        .id(Self.anchor)
        .accessibilityFocused(isFocused)
      switch viewModel.coachesState {
      case .loading:
        ProgressView().frame(maxWidth: .infinity).accessibilityLabel("Loading coaches")
      case .failed:
        Text("Couldn't load the coaches. Check your connection and try again.")
          .font(.brand(.subheadline))
          .foregroundStyle(Color.errorRed)
        Button("Try again") { Task { await viewModel.loadCoaches() } }.frame(minHeight: 44)
      case .ready:
        coaches
      }
    } header: {
      Text("Coaches present")
    }
  }

  @ViewBuilder
  private var coaches: some View {
    ForEach(viewModel.coachesAtEvent) { coach in
      EventCoachCard(
        coach: coach, schoolName: viewModel.schoolNames[coach.schoolId], isMet: viewModel.metCoachIds.contains(coach.id),
        onLogMeeting: { viewModel.startQuickLog(with: coach) },
        onRemove: { Task { await viewModel.removeCoach(id: coach.id) } })
      if viewModel.canFollowUp(with: coach) {
        EventFollowUpRow(coach: coach, sentOn: viewModel.followUpsSent[coach.id]) { viewModel.startFollowUp(with: coach) }
      }
    }
    .disabled(viewModel.isUpdatingCoaches)
    if viewModel.coachesAtEvent.contains(where: viewModel.canFollowUp) { ContactRuleNote() }
    let schools = viewModel.schoolChoices
    if schools.isEmpty {
      noSchools
    } else {
      if viewModel.coachesAtEvent.isEmpty { note("No coaches recorded at this event yet.") }
      addMenu(schools)
    }
  }

  private func addMenu(_ schools: [SchoolCoaches]) -> some View {
    Menu {
      ForEach(schools) { school in
        Section(school.name) {
          ForEach(school.coaches) { coach in
            Button("\(coach.fullName), \(coach.role.displayName)") { Task { await viewModel.addCoach(id: coach.id) } }
          }
          Button { viewModel.startNewCoach(at: school) } label: {
            Label("Add new coach at \(school.name)", systemImage: "plus")
          }
        }
      }
    } label: {
      Label("Add coach", systemImage: "plus.circle").frame(minHeight: 44)
    }
    .disabled(viewModel.isUpdatingCoaches)
  }

  /// A coach belongs to a saved school, so this leads to wherever one can be added.
  @ViewBuilder
  private var noSchools: some View {
    if viewModel.hasUnsavedSchools {
      note("Choose Contact for a school on your list to save it. Then you can add its coaches here.")
    } else {
      note("Add a school first, then pick the coaches you see from it.")
    }
    if EventSchools.hasList(forEventType: event.type) {
      NavigationLink(viewModel.hasUnsavedSchools ? "Go to your list" : "Add schools") { EventSchoolsView(event: event) }
        .frame(minHeight: 44)
    } else {
      Button("Choose a school") { viewModel.openEditForm() }.frame(minHeight: 44)
    }
  }

  private func note(_ text: LocalizedStringKey) -> some View {
    Text(text).font(.brand(.subheadline)).foregroundStyle(.secondary)
  }
}
