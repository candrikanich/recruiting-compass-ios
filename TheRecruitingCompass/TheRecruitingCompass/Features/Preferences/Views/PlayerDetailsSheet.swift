import SwiftUI

/// Player details for the athlete on screen, presented where someone is asked for a missing detail.
struct PlayerDetailsSheet: View {
  var initialTab: PlayerDetailsTab = .basics

  @Environment(AuthManager.self) private var authManager
  @Environment(FamilyManager.self) private var familyManager
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      // Without a target the editor would fall back to the signed-in parent's own row.
      if let targetUserId {
        PlayerDetailsView(
          preferenceService: PreferenceServiceImpl(supabaseManager: .shared),
          userRole: authManager.user?.role ?? .player,
          targetUserId: targetUserId,
          initialTab: initialTab,
          onDone: { dismiss() }
        )
      } else {
        ContentUnavailableView("Select an athlete first", systemImage: "person.crop.circle.badge.questionmark")
      }
    }
  }

  private var targetUserId: String? {
    PublicProfileTarget.userId(
      user: authManager.user, selectedAthleteUserId: familyManager.selectedAthlete?.userId)
  }
}

/// Shown in place of the school year while there is no graduation year to work it out from.
struct AddGraduationYearButton: View {
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Text("Add graduation year")
        .font(.brand(.caption, weight: .semibold))
        .foregroundStyle(Color.accentPrimary)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.accentPrimary, lineWidth: 1))
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("add-graduation-year")
  }
}
