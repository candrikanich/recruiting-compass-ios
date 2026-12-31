import SwiftUI

/// The coaches at a school the family wants to contact, each with their own message. There's no way to send to several at once.
struct EventCoachesToWrite: View {
  let row: EventSchool
  let viewModel: EventSchoolsViewModel
  let onWrite: (Coach, EventSchool) -> Void
  let onAdd: (EventSchool) -> Void
  @Environment(FeatureFlagStore.self) private var featureFlags: FeatureFlagStore?

  var body: some View {
    switch viewModel.coachesState {
    case .loading:
      ProgressView().frame(maxWidth: .infinity).accessibilityLabel("Loading coaches at \(row.name)")
    case .failed:
      Text("Couldn't load your coaches. Check your connection and try again.")
        .font(.brand(.subheadline))
        .foregroundStyle(Color.errorRed)
      Button("Try again") { Task { await viewModel.loadCoaches() } }.frame(minHeight: 44)
    case .ready:
      coaches
    }
  }

  @ViewBuilder
  private var coaches: some View {
    let coaches = viewModel.coaches(at: row)
    if coaches.isEmpty {
      Text("Save a coach from the school's official athletics site, then write to them here.")
        .font(.brand(.subheadline))
        .foregroundStyle(.secondary)
    }
    if featureFlags.isEnabled(.athleteMessages) {
      ForEach(coaches) { coach in
        if coach.email.nonBlankTrimmed == nil {
          NavigationLink("Add an email for \(coach.fullName) to write from here") { CoachDetailView(coachId: coach.id) }
            .frame(minHeight: 44)
        } else {
          Button("Write to \(coach.fullName)") { onWrite(coach, row) }.frame(minHeight: 44)
        }
      }
    }
    Button("Add a coach") { onAdd(row) }
      .frame(minHeight: 44)
      .accessibilityLabel("Add a coach at \(row.name)")
  }
}
