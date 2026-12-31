import SwiftUI

/// The follow-up to one coach the athlete met. They review and send each one themselves.
struct EventFollowUpRow: View {
  let coach: Coach
  let sentOn: Date?
  let onWrite: () -> Void
  @Environment(FeatureFlagStore.self) private var featureFlags: FeatureFlagStore?

  var body: some View {
    if let sentOn {
      Text("Follow-up sent \(sentOn.formatted(.dateTime.month(.abbreviated).day()))")
        .font(.brand(.caption, weight: .semibold))
        .foregroundStyle(Color.successGreen)
        .accessibilityLabel("Follow-up sent to \(coach.fullName) \(sentOn.formatted(.dateTime.month(.wide).day()))")
    }
    if featureFlags.isEnabled(.athleteMessages) {
      if coach.email.nonBlankTrimmed == nil {
        NavigationLink("Add an email for \(coach.fullName) to write from here") { CoachDetailView(coachId: coach.id) }
          .frame(minHeight: 44)
      } else {
        Button(action: onWrite) {
          Text(sentOn == nil ? "Follow up with \(coach.fullName)" : "Write again to \(coach.fullName)")
        }
        .frame(minHeight: 44)
      }
    }
  }
}
