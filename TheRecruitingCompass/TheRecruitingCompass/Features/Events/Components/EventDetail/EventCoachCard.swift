import SwiftUI

struct EventCoachCard: View {
  private enum Layout {
    static let cardSpacing: CGFloat = 12
    static let initialsSize: CGFloat = 36
    static let verticalPadding: CGFloat = 4
    static let contactSpacing: CGFloat = 12
    static let nameSpacing: CGFloat = 2
    static let rowSpacing: CGFloat = 10
    static let metSpacing: CGFloat = 6
  }

  let coach: Coach
  var schoolName: String?
  var isMet = false
  var onLogMeeting: () -> Void = {}
  var onRemove: () -> Void = {}
  @Environment(FeatureFlagStore.self) private var featureFlags: FeatureFlagStore?
  @State private var quickCommunicationContext: QuickCommunicationContext?

  /// Email goes through Quick Communication (guardian lock, send guardrails), never a raw `mailto:`,
  /// and disappears with the `athlete_messages` switch.
  @MainActor
  static func showsEmailAction(for coach: Coach, flags: FeatureFlagStore?) -> Bool {
    guard flags.isEnabled(.athleteMessages) else { return false }
    return coach.email?.isEmpty == false
  }

  static func quickCommunicationContext(for coach: Coach, schoolName: String?) -> QuickCommunicationContext {
    QuickCommunicationContext(coach: coach, schoolName: schoolName)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Layout.rowSpacing) {
      details
      if isMet {
        // A Label in a List pads its icon to the list's icon column.
        HStack(spacing: Layout.metSpacing) {
          Image(systemName: "checkmark.circle.fill")
          Text("Meeting logged")
        }
        .font(.brand(.caption, weight: .semibold))
        .foregroundStyle(Color.successGreen)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Meeting logged with \(coach.fullName)")
      }
      // Side by side when they fit, stacked at large text sizes.
      ViewThatFits(in: .horizontal) {
        HStack(spacing: Layout.contactSpacing) { actions }
        VStack(alignment: .leading, spacing: Layout.contactSpacing) { actions }
      }
      .buttonStyle(.bordered)
    }
    .padding(.vertical, Layout.verticalPadding)
  }

  @ViewBuilder
  private var actions: some View {
    Button(action: onLogMeeting) {
      Text(isMet ? "Log another" : "Log meeting").font(.brand(.subheadline, weight: .semibold)).frame(minHeight: 32)
    }
    .accessibilityLabel(isMet ? "Log another meeting with \(coach.fullName)" : "Log meeting with \(coach.fullName)")
    Button(role: .destructive, action: onRemove) {
      Text("Remove").font(.brand(.subheadline, weight: .semibold)).frame(minHeight: 32)
    }
    .accessibilityLabel("Remove \(coach.fullName)")
  }

  @ViewBuilder
  private var details: some View {
    HStack(spacing: Layout.cardSpacing) {
      initialsCircle

      VStack(alignment: .leading, spacing: Layout.nameSpacing) {
        Text(coach.fullName)
          .font(.brand(.subheadline))
          .fontWeight(.medium)
        Text(verbatim: roleAndSchool)
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
      }

      Spacer()

      contactButtons
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(coachAccessibilityLabel)
  }

  private var roleAndSchool: String {
    [coach.role.displayName, schoolName].compactMap(\.self).joined(separator: " \u{00B7} ")
  }

  private var coachAccessibilityLabel: String {
    var parts = [coach.fullName, coach.role.displayName] + [schoolName].compactMap(\.self)
    if let email = coach.email, !email.isEmpty { parts.append(email) }
    if let phone = coach.phone, !phone.isEmpty { parts.append(phone) }
    return String(localized: "\(parts.joined(separator: ", "))")
  }

  @ViewBuilder
  private var initialsCircle: some View {
    Text(coach.initials)
      .font(.brand(.caption))
      .bold()
      .foregroundStyle(.white)
      .frame(width: Layout.initialsSize, height: Layout.initialsSize)
      .background(coach.role.badgeColor)
      .clipShape(Circle())
      .accessibilityHidden(true)
  }

  @ViewBuilder
  private var contactButtons: some View {
    HStack(spacing: Layout.contactSpacing) {
      if Self.showsEmailAction(for: coach, flags: featureFlags) {
        Button {
          quickCommunicationContext = Self.quickCommunicationContext(for: coach, schoolName: schoolName)
        } label: {
          Image(systemName: "envelope")
            .font(.brand(.body))
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Email \(coach.fullName)"))
      }

      if let phone = coach.phone, !phone.isEmpty,
         let phoneURL = URL(string: "tel:\(phone)") {
        Link(destination: phoneURL) {
          Image(systemName: "phone")
            .font(.brand(.body))
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(String(localized: "Call \(coach.fullName)"))
      }
    }
    .foregroundStyle(Color.accentColor)
    .sheet(item: $quickCommunicationContext) { context in
      QuickCommunicationView(context: context)
    }
  }
}
