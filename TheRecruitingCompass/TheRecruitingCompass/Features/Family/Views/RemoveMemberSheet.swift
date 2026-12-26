import SwiftUI

/// Asks for a deliberate hold before a family member loses access, in place of the old tap-through dialog.
struct RemoveMemberSheet: View {
  let memberName: String?
  let onRemove: () -> Void
  let onCancel: () -> Void

  private var question: String {
    memberName.map { String(localized: "Remove \($0) from family?") }
      ?? String(localized: "Remove this member from the family?")
  }

  var body: some View {
    VStack(spacing: 20) {
      VStack(spacing: 8) {
        Text("Remove family member")
          .font(.brand(.title3, weight: .semibold))
        Text(question)
          .font(.brand(.body))
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)
      }
      HoldToConfirmButton(
        title: String(localized: "Hold to remove"),
        completedTitle: String(localized: "Removing…"),
        confirmationTitle: String(localized: "Remove family member"),
        confirmationButtonTitle: String(localized: "Remove"),
        onConfirm: onRemove
      )
      .accessibilityIdentifier("remove-member-hold")
      Button("Cancel", action: onCancel)
        .frame(minHeight: 44)
        .accessibilityIdentifier("remove-member-cancel")
    }
    .padding(24)
    .presentationDetents([.height(300), .medium])
    .presentationDragIndicator(.visible)
  }
}
