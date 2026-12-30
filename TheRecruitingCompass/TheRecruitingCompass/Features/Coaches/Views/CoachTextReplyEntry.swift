import SwiftUI

/// What "A coach texted me" has open. Each screen owns one and shows it with `coachTextReply`:
/// the button sits in layouts that are rebuilt on rotation, which would close the sheet and lose
/// what was typed.
struct CoachTextReplyLaunch {
  var context: QuickCommunicationContext?
  var isPickingCoach = false
}

/// "A coach texted me" on coach and school detail. Hidden with no coach to answer, or while
/// messages are switched off. Asks which coach when there's more than one.
struct CoachTextReplyEntry: View {
  let coaches: [Coach]
  let schoolName: String?

  @Binding var launch: CoachTextReplyLaunch
  @Environment(FeatureFlagStore.self) private var featureFlags: FeatureFlagStore?

  var body: some View {
    let entry = QuickCommEntry.resolve(coaches: coaches, flags: featureFlags)
    if entry != .none {
      Button {
        switch entry {
        case .none: break
        case .direct(let coach): launch.context = QuickCommunicationContext(coach: coach, schoolName: schoolName)
        case .pickCoach: launch.isPickingCoach = true
        }
      } label: {
        HStack(spacing: 12) {
          Image(systemName: "bubble.left.and.text.bubble.right")
            .foregroundStyle(Color.accentPrimary)
            .accessibilityHidden(true)
          VStack(alignment: .leading, spacing: 2) {
            Text("A coach texted me")
              .font(.brand(.body, weight: .medium))
              .foregroundStyle(.primary)
            Text("Get help writing back")
              .font(.brand(.caption))
              .foregroundStyle(.secondary)
          }
          .multilineTextAlignment(.leading)
          Spacer(minLength: 0)
          Image(systemName: "chevron.right")
            .font(.brand(.caption, weight: .semibold))
            .foregroundStyle(.tertiary)
            .accessibilityHidden(true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background(Color.Surface.card)
        .clipShape(.rect(cornerRadius: 12))
        .contentShape(Rectangle())
        .brandShadowMd()
      }
      .buttonStyle(.plain)
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("coachTextReplyEntry")
    }
  }
}

extension View {
  /// Shows what `CoachTextReplyEntry` opens. Attach it to the screen, not beside the button.
  func coachTextReply(
    _ launch: Binding<CoachTextReplyLaunch>, coaches: [Coach], schoolName: String?
  ) -> some View {
    confirmationDialog(
      "Which coach texted you?", isPresented: launch.isPickingCoach, titleVisibility: .visible
    ) {
      ForEach(coaches) { coach in
        Button(coach.fullName) {
          launch.wrappedValue.context = QuickCommunicationContext(coach: coach, schoolName: schoolName)
        }
      }
    }
    .sheet(item: launch.context) { CoachTextReplyView(context: $0) }
  }
}
