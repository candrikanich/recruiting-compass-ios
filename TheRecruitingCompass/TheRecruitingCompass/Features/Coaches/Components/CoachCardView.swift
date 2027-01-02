import SwiftUI

enum CoachCardVariant: Sendable {
  case compact
  case full
}

struct CoachCardView: View {
  let coach: Coach
  var variant: CoachCardVariant = .full
  /// Show the school logo + name subtitle. Only meaningful for `.full`
  /// (true in the cross-school directory, false in the same-school manage list).
  var showSchoolMeta: Bool = false
  var schoolName: String = ""
  var schoolLogoUrl: String?
  var schoolInitials: String = ""
  var recruitsMyArea = false

  /// When set, email and text buttons open Quick Communication sheet instead of Mail/Messages.
  var onQuickCommunication: ((QuickCommunicationContext) -> Void)?

  var body: some View {
    switch variant {
    case .compact: compactBody
    case .full: fullBody
    }
  }

  // MARK: - Compact (school-sidebar): name + role badge + icons only

  @ViewBuilder private var compactBody: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 8) {
        Text(coach.fullName)
          .font(.brand(.body))
          .fontWeight(.medium)
          .foregroundStyle(.primary)

        Spacer()

        CoachCardRoleBadge(role: coach.role)
      }

      if recruitsMyArea { AreaCoachBadge() }
      CoachCardActionsSection(coach: coach, schoolName: schoolName, onQuickCommunication: onQuickCommunication)
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .contain)
  }

  // MARK: - Full (directory / manage): header + contact rows + icons

  @ViewBuilder private var fullBody: some View {
    VStack(alignment: .leading, spacing: 12) {
      CoachCardHeaderSection(
        coach: coach,
        showSchoolMeta: showSchoolMeta,
        schoolName: schoolName,
        schoolLogoUrl: schoolLogoUrl,
        schoolInitials: schoolInitials
      )
      if recruitsMyArea { AreaCoachBadge() }
      CoachCardContentSection(coach: coach)
      CoachCardActionsSection(coach: coach, schoolName: schoolName, onQuickCommunication: onQuickCommunication)
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color(uiColor: .secondarySystemBackground))
    .overlay(
      RoundedRectangle(cornerRadius: 12)
        .stroke(Color(uiColor: .separator), lineWidth: 1)
    )
    .clipShape(.rect(cornerRadius: 12))
    .brandShadowSm()
    .hoverEffect(.highlight)
    .accessibilityElement(children: .contain)
  }
}

// MARK: - Header

private struct CoachCardHeaderSection: View {
  let coach: Coach
  let showSchoolMeta: Bool
  let schoolName: String
  let schoolLogoUrl: String?
  let schoolInitials: String

  var body: some View {
    HStack(spacing: 12) {
      if showSchoolMeta {
        SchoolLogoAvatar(logoUrl: schoolLogoUrl, initials: schoolInitials)
      }

      VStack(alignment: .leading, spacing: 4) {
        Text(coach.fullName)
          .font(.brand(.headline))
          .foregroundStyle(.primary)

        if showSchoolMeta {
          Text(schoolName)
            .font(.brand(.subheadline))
            .foregroundStyle(.secondary)
        }
      }

      Spacer()

      CoachCardRoleBadge(role: coach.role)
    }
  }
}

private struct CoachCardRoleBadge: View {
  let role: CoachRole

  var body: some View {
    Text(role.displayName)
      .font(.brand(.caption))
      .fontWeight(.medium)
      .foregroundStyle(.white)
      .padding(.horizontal, 10)
      .padding(.vertical, 4)
      .background(role.badgeColor)
      .clipShape(Capsule())
      .accessibilityLabel(String(localized: "Role: \(role.displayName)"))
      .accessibilityAddTraits(.isStaticText)
  }
}

// MARK: - Content

private struct CoachCardContentSection: View {
  let coach: Coach

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      if let email = coach.contactEmail {
        contactRow(icon: "envelope", text: email)
      }

      if let phone = coach.contactPhone {
        contactRow(icon: "phone", text: phone)
      }

      if let lastContact = coach.lastContactDateParsed {
        lastContactRow(date: lastContact)
      }
    }
  }
}

private func contactRow(icon: String, text: String) -> some View {
  HStack(spacing: 8) {
    Image(systemName: icon)
      .font(.brand(.caption))
      .foregroundStyle(.secondary)
      .frame(width: 16)
      .accessibilityHidden(true)

    Text(text)
      .font(.brand(.subheadline))
      .foregroundStyle(.secondary)
  }
}

private func lastContactRow(date: Date) -> some View {
  HStack(spacing: 8) {
    Image(systemName: "clock")
      .font(.brand(.caption))
      .foregroundStyle(.secondary)
      .frame(width: 16)
      .accessibilityHidden(true)

    Text("Last contact: \(RelativeTimeFormatter.string(from: date))")
      .font(.brand(.caption))
      .foregroundStyle(Color.tertiaryText)
  }
}

// MARK: - Actions (canonical 5: Email, Text, Call, X, Instagram)

private struct CoachCardActionsSection: View {
  let coach: Coach
  let schoolName: String
  var onQuickCommunication: ((QuickCommunicationContext) -> Void)?

  @Environment(\.sizeCategory) private var sizeCategory
  @Environment(FeatureFlagStore.self) private var featureFlags: FeatureFlagStore?

  var body: some View {
    HStack(spacing: 2) {
      ForEach(CoachChannel.visible(for: coach, outreachEnabled: featureFlags.isEnabled(.athleteMessages)),
              id: \.self) { channel in
        channelButton(channel)
      }
      Spacer()
    }
  }

  @ViewBuilder
  private func channelButton(_ channel: CoachChannel) -> some View {
    switch channel {
    case .email:
      if let email = coach.contactEmail {
        outreachButton(icon: "envelope.fill", color: Color.accentPrimary, label: String(localized: "Email coach"),
                       channel: .email, fallback: .email(email), value: email)
      }
    case .text:
      if let phone = coach.contactPhone {
        outreachButton(icon: "message.fill", color: .successGreen, label: String(localized: "Text coach"),
                       channel: .text, fallback: .phone(phone), value: phone)
      }
    // Call is always the OS dialer, never the Quick Communication modal.
    case .call:
      if let phone = coach.contactPhone { CommunicationButton(type: .call(phone), value: phone) }
    case .twitter:
      if let twitter = coach.contactTwitter { CommunicationButton(type: .twitter(twitter), value: twitter) }
    case .instagram:
      if let instagram = coach.contactInstagram {
        CommunicationButton(type: .instagram(instagram), value: instagram)
      }
    }
  }

  @ViewBuilder
  private func outreachButton(icon: String, color: Color, label: String,
                              channel: QuickCommunicationViewModel.SendChannel,
                              fallback: CommunicationType, value: String) -> some View {
    if let onQuickCommunication {
      quickCommunicationTriggerButton(
        icon: icon,
        color: color,
        label: label,
        hint: "Opens Quick Communication with templates"
      ) {
        onQuickCommunication(QuickCommunicationContext(coach: coach, schoolName: schoolName, channel: channel))
      }
    } else {
      CommunicationButton(type: fallback, value: value)
    }
  }

  private func quickCommunicationTriggerButton(
    icon: String,
    color: Color,
    label: String,
    hint: String,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Image(systemName: icon)
        .font(.system(size: sizeCategory.isAccessibilityCategory ? 24 : 18))
        .foregroundStyle(color)
        .frame(minWidth: 36, minHeight: 44)
        .contentShape(Rectangle())
    }
    .accessibilityLabel(label)
    .accessibilityHint(hint)
  }
}

#Preview("Full — directory (school meta)") {
  CoachCardView(
    coach: Coach(
      id: "1",
      firstName: "John",
      lastName: "Smith",
      email: "john@university.edu",
      phone: "555-0123",
      position: "head",
      schoolId: "school-1",
      twitterHandle: "@coachsmith",
      instagramHandle: "@coachsmith",
      notes: "Great recruiter",
      lastContactDate: "2026-01-15T10:00:00Z",
      createdAt: "2025-01-01T00:00:00Z",
      updatedAt: "2026-01-15T10:00:00Z"
    ),
    variant: .full,
    showSchoolMeta: true,
    schoolName: "State University",
    schoolLogoUrl: nil,
    schoolInitials: "SU"
  )
  .padding()
}

#Preview("Compact — school sidebar") {
  CoachCardView(
    coach: Coach(
      id: "2",
      firstName: "Jane",
      lastName: "Doe",
      email: "jane@university.edu",
      phone: "555-0199",
      position: "assistant",
      schoolId: "school-1",
      twitterHandle: nil,
      instagramHandle: nil,
      notes: nil,
      lastContactDate: nil,
      createdAt: "2025-01-01T00:00:00Z",
      updatedAt: "2026-01-15T10:00:00Z"
    ),
    variant: .compact
  )
  .padding()
}
