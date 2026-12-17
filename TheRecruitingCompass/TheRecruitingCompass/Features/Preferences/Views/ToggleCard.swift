import SwiftUI

struct ToggleCard: View {
  let icon: String
  let label: String
  @Binding var isOn: Bool
  let onChange: () -> Void
  var isComingSoon: Bool = false

  var body: some View {
    Button {
      guard !isComingSoon else { return }
      isOn.toggle()
      onChange()
    } label: {
      VStack(spacing: 8) {
        Image(systemName: icon)
          .font(.brand(.title2))
          .foregroundStyle(isComingSoon ? Color.iconGray.opacity(0.5) : (isOn ? Color.accentPrimary : Color.iconGray))

        Text(label)
          .font(.brand(.caption))
          .fontWeight(.medium)
          .foregroundStyle(isComingSoon ? Color.secondary.opacity(0.5) : Color.primary)
          .multilineTextAlignment(.center)
          .lineLimit(2)

        if isComingSoon {
          Text("Coming soon")
            .font(.brand(.caption2, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            .background(Color(.systemGray5))
            .clipShape(.rect(cornerRadius: 4))
        } else if isOn {
          Image(systemName: "checkmark.circle.fill")
            .font(.brand(.caption))
            .foregroundStyle(Color.successGreen)
        } else {
          Image(systemName: "circle")
            .font(.brand(.caption))
            .foregroundStyle(Color.iconGray)
        }
      }
      .frame(maxWidth: .infinity)
      .padding(.vertical, 12)
      .background(
        RoundedRectangle(cornerRadius: 8)
          .fill(isComingSoon
                ? Color(.systemGray6).opacity(0.5)
                : (isOn ? Color.accentPrimary.opacity(0.1) : Color(.systemGray6)))
      )
      .overlay(
        RoundedRectangle(cornerRadius: 8)
          .stroke(isOn && !isComingSoon ? Color.accentPrimary : Color.clear, lineWidth: 3)
      )
      .scaleEffect(isOn && !isComingSoon ? 1.0 : 0.98)
    }
    .buttonStyle(.plain)
    .disabled(isComingSoon)
    .accessibilityLabel(
      isComingSoon
        ? String(localized: "\(label) coming soon")
        : String(localized: "\(label) \(isOn ? "enabled" : "disabled")")
    )
    .accessibilityHint(isComingSoon ? "Not yet available" : "Tap to toggle")
    .accessibilityAddTraits(isOn && !isComingSoon ? .isSelected : [])
  }
}
