import SwiftUI

struct NotificationToggleChip: View {
  let label: String
  var systemImage: String?
  let isActive: Bool
  let action: () -> Void

  static func accessibilityLabel(for label: String, isActive: Bool) -> String {
    String(localized: "\(label) filter\(isActive ? ", selected" : "")")
  }

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        if let systemImage {
          Image(systemName: systemImage).accessibilityHidden(true)
        }
        Text(label)
      }
        .font(.brand(.subheadline, weight: .semibold))
        .foregroundStyle(isActive ? .white : .secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(isActive ? Color.accentPrimary : Color(.systemBackground))
        .overlay(
          RoundedRectangle(cornerRadius: 8)
            .stroke(Color.secondary.opacity(0.3), lineWidth: isActive ? 0 : 1)
        )
        .clipShape(.rect(cornerRadius: 8))
    }
    .buttonStyle(.tapTarget)
    .accessibilityLabel(NotificationToggleChip.accessibilityLabel(for: label, isActive: isActive))
    .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)
  }
}
