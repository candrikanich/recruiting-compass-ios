import SwiftUI

/// Profile details that would make a first message stronger, with one link for each page they're
/// edited on. Mirrors the profile links in web `MissingInfoStep.vue`.
struct ProfileGaps: View {
  let gaps: [(page: ProfilePage, titles: [String])]
  let showsFilmTip: Bool
  let onEdit: (ProfilePage) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("Your profile could also add:")
        .font(.brand(.subheadline, weight: .medium))
      ForEach(gaps, id: \.page) { gap in
        let titles = gap.titles.joined(separator: ", ")
        VStack(alignment: .leading, spacing: 0) {
          Text(titles)
            .font(.brand(.body))
          EditInProfileButton(page: gap.page, detail: titles, onEdit: onEdit)
        }
      }
      if showsFilmTip {
        Text(VideoLink.lengthTip)
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("quickCommProfileGaps")
  }
}

struct EditInProfileButton: View {
  let page: ProfilePage
  let detail: String
  let onEdit: (ProfilePage) -> Void

  var body: some View {
    Button("Edit in profile") { onEdit(page) }
      .font(.brand(.body, weight: .medium))
      .frame(minHeight: 44)
      .accessibilityLabel(String(localized: "Edit in profile: \(detail)"))
      .accessibilityIdentifier("quickCommEditProfile-\(page.rawValue)")
  }
}

/// The profile screen a missing detail is edited on, for the athlete the message is from.
struct ProfilePageSheet: View {
  let page: ProfilePage

  @Environment(FamilyManager.self) private var familyManager
  @Environment(AuthManager.self) private var authManager
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    switch page {
    case .basics: PlayerDetailsSheet(initialTab: .basics)
    case .athletics: PlayerDetailsSheet(initialTab: .athletics)
    case .academics: PlayerDetailsSheet(initialTab: .academics)
    case .name:
      NavigationStack { ProfileView(onClose: { dismiss() }) }
    case .homeLocation:
      NavigationStack {
        HomeLocationView(
          preferenceService: PreferenceServiceImpl(supabaseManager: .shared),
          targetUserId: familyManager.selectedAthlete?.userId ?? authManager.user?.id,
          onDone: { dismiss() })
      }
    }
  }
}

/// Closing questions to start from. Picking one fills the field under it.
struct ClosingStarterList: View {
  let starters: [String]
  @Binding var text: String

  var body: some View {
    VStack(spacing: 8) {
      ForEach(starters, id: \.self) { starter in
        MessageOptionRow(label: "\(starter)", isOn: text == starter) { text = starter }
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("quickCommClosingStarters")
  }
}
