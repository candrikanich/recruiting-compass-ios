import SwiftUI

/// Says the plan is read-only for as long as it is. Not dismissible: it explains why nothing can be changed. Like
/// `TrialBanner` it keeps an empty slot otherwise, so the Plan sheet survives a purchase that hides the banner.
struct ReadOnlyBanner: View {
  @Environment(EntitlementStore.self) private var entitlementStore
  @Environment(AuthManager.self) private var authManager
  @State private var plan = PlanPresentation()

  var body: some View {
    @Bindable var plan = plan
    VStack(spacing: 0) {
      if entitlementStore.isReadOnly {
        ReadOnlyBannerContent(role: authManager.user?.role, onSeePlan: plan.seePlan)
      }
    }
    .sheet(isPresented: $plan.isShowing) {
      PlanSheet(onDone: { plan.isShowing = false })
    }
  }
}

struct ReadOnlyBannerContent: View {
  let role: UserRole?
  var onSeePlan: () -> Void = {}

  var body: some View {
    VStack(spacing: 2) {
      Text(WriteGate.message(for: role))
        .font(.brand(.subheadline))
        .multilineTextAlignment(.center)
      if role == .parent {
        Button(TrialCopy.seePlanLink, action: onSeePlan)
          .font(.brand(.subheadline).weight(.semibold))
          .underline()
          .frame(minHeight: 44)
          .accessibilityIdentifier("read-only-banner-see-plan")
      }
    }
    .padding(.vertical, role == .parent ? 4 : 10)
    .frame(maxWidth: .infinity)
    .padding(.horizontal)
    .foregroundStyle(Color(light: Color.Brand.gold700, dark: Color.Brand.gold100))
    .background(Color(light: Color.Brand.gold100, dark: Color.Brand.gold900))
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("read-only-banner")
  }
}

#Preview("Read-only banner, demo data") {
  VStack(spacing: 12) {
    ReadOnlyBannerContent(role: .parent)
    ReadOnlyBannerContent(role: .player)
  }
}
