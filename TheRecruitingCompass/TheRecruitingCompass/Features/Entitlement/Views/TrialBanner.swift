import SwiftUI

/// Slim notice for the last 7 days of a trial. Renders nothing otherwise, so callers can place it unconditionally.
struct TrialBanner: View {
  @Environment(EntitlementStore.self) private var entitlementStore

  var body: some View {
    if let days = entitlementStore.trialBannerDays {
      Text(TrialCopy.bannerMessage(daysLeft: days))
        .font(.brand(.subheadline))
        .frame(maxWidth: .infinity, minHeight: 44)
        .padding(.horizontal)
        .foregroundStyle(Color(light: Color.Brand.gold700, dark: Color.Brand.gold100))
        .background(Color(light: Color.Brand.gold100, dark: Color.Brand.gold900))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(TrialCopy.bannerMessage(daysLeft: days))
        .accessibilityIdentifier("trial-banner")
    }
  }
}
