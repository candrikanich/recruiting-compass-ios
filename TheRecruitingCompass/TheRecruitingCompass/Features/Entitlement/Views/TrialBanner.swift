import SwiftUI

/// Slim notice for the last 7 days of a trial. Otherwise it keeps an empty, zero-height slot (the Plan sheet hangs
/// off it), which still takes one spacing gap in a spaced stack: place it in a `VStack(spacing: 0)`.
struct TrialBanner: View {
  @Environment(EntitlementStore.self) private var entitlementStore

  var body: some View {
    TrialBannerPresenter(daysLeft: entitlementStore.trialBannerDays)
  }
}

@MainActor @Observable
final class PlanPresentation {
  var isShowing = false

  func seePlan() {
    isShowing = true
  }

  nonisolated deinit {}
}

/// Owns the Plan sheet. The sheet hangs off a container that always exists, so it survives the banner disappearing
/// while it is open (a purchase from inside it flips the family out of `trialing`).
struct TrialBannerPresenter: View {
  let daysLeft: Int?
  @State var plan = PlanPresentation()

  var body: some View {
    @Bindable var plan = plan
    VStack(spacing: 0) {
      if let daysLeft {
        TrialBannerContent(daysLeft: daysLeft, onSeePlan: plan.seePlan)
      }
    }
    .sheet(isPresented: $plan.isShowing) {
      PlanSheet(onDone: { plan.isShowing = false })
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
