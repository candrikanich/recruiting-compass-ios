import SwiftUI

/// Identity card: school-logo avatar, name / role / school, edit & delete
/// actions, and a contact block (email, phone, socials) — mirroring the web
/// coach identity card.
struct CoachDetailHeader: View {
  let coach: Coach
  let school: School?
  var onEdit: () -> Void = {}
  var onDelete: () -> Void = {}
  /// Email is outreach: it opens Quick Communication (guardian lock, guardrails), never a raw `mailto:`.
  var onEmail: () -> Void = {}
  var recruitsMyArea = false
  /// Marks or clears this coach as the area coach. Nil until the school is known.
  var onToggleArea: (() -> Void)?

  @Environment(\.openURL) private var openURL
  @Environment(FeatureFlagStore.self) private var featureFlags: FeatureFlagStore?

  @MainActor
  static func shows(_ channel: CoachChannel, for coach: Coach, flags: FeatureFlagStore?) -> Bool {
    CoachChannel.visible(for: coach, outreachEnabled: flags.isEnabled(.athleteMessages)).contains(channel)
  }

  private func shows(_ channel: CoachChannel) -> Bool {
    Self.shows(channel, for: coach, flags: featureFlags)
  }

  private var hasContact: Bool {
    coach.contactEmail != nil || coach.contactPhone != nil
      || coach.contactTwitter != nil || coach.contactInstagram != nil
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .top, spacing: 12) {
        SchoolLogoAvatar(logoUrl: school?.faviconUrl, initials: coach.initials,
                         size: 40, accessibilitySize: 52, cornerRadius: 10)

        VStack(alignment: .leading, spacing: 2) {
          Text(coach.fullName)
            .font(.brand(.headline))
            .accessibilityAddTraits(.isHeader)
          Text(coach.role.displayName)
            .font(.brand(.subheadline))
            .foregroundStyle(.secondary)
          if let school {
            Text(school.name)
              .font(.brand(.subheadline))
              .foregroundStyle(Color.accentPrimary)
          }
          if recruitsMyArea { AreaCoachBadge() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }

      HStack(spacing: 8) {
        iconButton(system: "pencil", tint: Color.accentPrimary, bg: Color.Brand.forest100,
                   label: "Edit coach", action: onEdit)
        iconButton(system: "trash", tint: Color.Brand.red600, bg: Color.Brand.red100,
                   label: "Delete coach", action: onDelete)
        Spacer(minLength: 0)
      }

      if let onToggleArea {
        Button(recruitsMyArea ? "Clear area coach" : "Mark as my area coach", action: onToggleArea)
          .font(.brand(.subheadline, weight: .medium))
          .buttonStyle(.bordered)
          .frame(minHeight: 44)
          .accessibilityIdentifier("coachAreaToggle")
      }

      if hasContact {
        Divider()
        contactBlock
      }
    }
    .frame(maxWidth: .infinity)
  }

  @ViewBuilder
  private var contactBlock: some View {
    VStack(alignment: .leading, spacing: 8) {
      if let email = coach.contactEmail, shows(.email) {
        contactRow(icon: "envelope", asset: nil, text: email, tint: Color.accentPrimary, action: onEmail)
      }
      if let phone = coach.contactPhone {
        contactRow(icon: "phone", asset: nil, text: PhoneFormatter.formatDisplay(phone), tint: .primary) {
          open(.call(phone), value: phone)
        }
      }
      if shows(.twitter) || shows(.instagram) {
        HStack(spacing: 16) {
          if let twitter = coach.contactTwitter {
            socialLink(asset: "LogoX", handle: twitter) { open(.twitter(twitter), value: twitter) }
          }
          if let instagram = coach.contactInstagram, shows(.instagram) {
            socialLink(asset: "LogoInstagram", handle: instagram) { open(.instagram(instagram), value: instagram) }
          }
        }
      }
    }
  }

  private func open(_ type: CommunicationType, value: String) {
    guard let url = type.url(for: value) else { return }
    openURL(url)
  }

  @ViewBuilder
  private func contactRow(icon: String?, asset: String?, text: String, tint: Color,
                          action: @escaping () -> Void) -> some View {
    Button(action: action) {
      HStack(spacing: 8) {
        if let icon {
          Image(systemName: icon).font(.brand(.caption)).frame(width: 16).foregroundStyle(.secondary)
        }
        Text(text).font(.brand(.subheadline)).foregroundStyle(tint)
        Spacer(minLength: 0)
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plainTapTarget)
    .accessibilityLabel(text)
  }

  @ViewBuilder
  private func socialLink(asset: String, handle: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      HStack(spacing: 6) {
        Image(asset).renderingMode(.template).resizable().scaledToFit()
          .frame(width: 14, height: 14).foregroundStyle(.secondary)
        Text(handle.hasPrefix("@") ? String(handle.dropFirst()) : handle)
          .font(.brand(.subheadline)).foregroundStyle(.primary)
        Image(systemName: "arrow.up.right")
          .font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plainTapTarget)
    .accessibilityLabel("Open \(handle)")
  }

  @ViewBuilder
  private func iconButton(system: String, tint: Color, bg: Color,
                          label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: system)
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(tint)
        .frame(width: 36, height: 36)
        .background(bg)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
    .buttonStyle(.tapTarget)
    .accessibilityLabel(label)
  }
}

#Preview {
  CoachDetailHeader(
    coach: Coach(
      id: "1", firstName: "Jane", lastName: "Smith",
      email: "coach@example.com", phone: "555-123-4567", position: "head",
      schoolId: "school-1", twitterHandle: "@coachsmith", instagramHandle: "@coachsmith",
      createdAt: "2025-01-01T00:00:00Z", updatedAt: "2026-01-15T10:00:00Z"
    ),
    school: nil
  )
  .padding()
}
