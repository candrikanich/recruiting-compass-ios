import SwiftUI

/// Slim notice for the last 7 days of a trial. Renders nothing otherwise, so callers can place it unconditionally.
struct TrialBanner: View {
  @Environment(EntitlementStore.self) private var entitlementStore
  @State private var isShowingPlan = false

  var body: some View {
    if let days = entitlementStore.trialBannerDays {
      TrialBannerContent(daysLeft: days, onSeePlan: { isShowingPlan = true })
        .sheet(isPresented: $isShowingPlan) {
          PlanSheet(onDone: { isShowingPlan = false })
        }
    }
  }
}

/// The Plan screen in its own navigation stack, for presenting from the banner.
struct PlanSheet: View {
  let onDone: () -> Void

  var body: some View {
    NavigationStack {
      PlanView()
        .toolbar {
          ToolbarItem(placement: .confirmationAction) {
            Button("Done", action: onDone)
          }
        }
    }
  }
}

struct TrialBannerContent: View {
  let daysLeft: Int
  var onSeePlan: () -> Void = {}

  var body: some View {
    VStack(spacing: 2) {
      Text(TrialCopy.bannerMessage(daysLeft: daysLeft))
        .font(.brand(.subheadline))
        .multilineTextAlignment(.center)
      Button(TrialCopy.seePlanLink, action: onSeePlan)
        .font(.brand(.subheadline).weight(.semibold))
        .underline()
        .frame(minHeight: 44)
        .accessibilityIdentifier("trial-banner-see-plan")
    }
    .padding(.vertical, 4)
    .frame(maxWidth: .infinity)
    .padding(.horizontal)
    .foregroundStyle(Color(light: Color.Brand.gold700, dark: Color.Brand.gold100))
    .background(Color(light: Color.Brand.gold100, dark: Color.Brand.gold900))
    .accessibilityIdentifier("trial-banner")
  }
}

#Preview("Trial banner, demo data") {
  VStack(spacing: 12) {
    TrialBannerContent(daysLeft: 5)
    TrialBannerContent(daysLeft: 1)
    TrialBannerContent(daysLeft: 0)
  }
}
