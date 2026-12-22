import SwiftUI

struct RoleSelectionCard: View {
  let role: UserRole
  let isSelected: Bool
  let action: () -> Void
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @ScaledMetric(relativeTo: .title2) private var roleIconSize: CGFloat = 28
  @ScaledMetric(relativeTo: .title2) private var checkmarkSize: CGFloat = 24

  var body: some View {
    Button(action: action) {
      Group {
        // Beside the icons, large text gets so narrow that words break in half.
        if dynamicTypeSize.isAccessibilitySize {
          VStack(alignment: .leading, spacing: 12) {
            HStack {
              roleIcon
              Spacer()
              checkmark
            }
            wording
          }
        } else {
          HStack(spacing: 12) {
            roleIcon
            wording
            checkmark
          }
        }
      }
      .padding(16)
      .background(
        isSelected
          ? Color.accentFill
          : Color.accentFill.opacity(0.85)
      )
      .clipShape(.rect(cornerRadius: 12))
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel(role.signupAccessibilityLabel)
    .accessibilityValue(isSelected ? "Selected" : "Not selected")
    .accessibilityAddTraits(.isButton)
  }

  @ViewBuilder
  private var roleIcon: some View {
    Image(systemName: role.icon)
      .font(.system(size: roleIconSize))
      .foregroundStyle(.white)
      .accessibilityHidden(true)
  }

  @ViewBuilder
  private var wording: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(role.signupTitle)
        .font(.brand(.callout, weight: .semibold))
        .foregroundStyle(.white)

      Text(role.description)
        .font(.brand(.caption))
        .foregroundStyle(Color(light: Color.Brand.forest100, dark: Color.white))
        .fixedSize(horizontal: false, vertical: true)
    }
    .multilineTextAlignment(.leading)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  @ViewBuilder
  private var checkmark: some View {
    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
      .font(.system(size: checkmarkSize))
      .foregroundStyle(isSelected ? .white : Color.Brand.forest200)
      .accessibilityHidden(true)
  }
}

#Preview {
  @Previewable @State var selectedRole: UserRole? = .parent

  VStack(spacing: 12) {
    RoleSelectionCard(
      role: .parent,
      isSelected: selectedRole == .parent,
      action: { selectedRole = .parent }
    )

    RoleSelectionCard(
      role: .player,
      isSelected: selectedRole == .player,
      action: { selectedRole = .player }
    )
  }
  .padding()
}
