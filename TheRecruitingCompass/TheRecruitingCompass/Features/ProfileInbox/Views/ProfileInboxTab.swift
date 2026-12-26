import SwiftUI

/// Wires the Inbox to the live services and the active family for Player details.
struct ProfileInboxTab: View {
  @Environment(FamilyManager.self) private var familyManager
  @Environment(AuthManager.self) private var authManager

  var body: some View {
    ProfileInboxView(
      familyUnitId: familyManager.familyUnitId, userId: authManager.user?.id,
      inboxService: ProfileInboxAPIClient.live(),
      interactionsService: InteractionsServiceImpl(supabaseManager: .shared))
  }
}
