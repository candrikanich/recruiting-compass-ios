import SwiftUI

/// Slim notice for the last 7 days of a trial. Renders nothing otherwise, so callers can place it unconditionally.
struct TrialBanner: View {
  @Environment(EntitlementStore.self) private var entitlementStore

  var body: some View {
    if let days = entitlementStore.trialBannerDays {
      TrialBannerContent(daysLeft: days)
    }
  }
}

struct TrialBannerContent: View {
  let daysLeft: Int

  var body: some View {
    Text(TrialCopy.bannerMessage(daysLeft: daysLeft))
      .font(.brand(.subheadline))
      .multilineTextAlignment(.center)
      .padding(.vertical, 8)
      .frame(maxWidth: .infinity, minHeight: 44)
      .padding(.horizontal)
      .foregroundStyle(Color(light: Color.Brand.gold700, dark: Color.Brand.gold100))
      .background(Color(light: Color.Brand.gold100, dark: Color.Brand.gold900))
      .accessibilityElement(children: .combine)
      .accessibilityLabel(TrialCopy.bannerMessage(daysLeft: daysLeft))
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
