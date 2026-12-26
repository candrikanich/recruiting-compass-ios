import SwiftUI

/// Small, dismissible banner for founding families (D10). Mirrors the web banner's wording.
struct FoundingBanner: View {
  static let title = "Founding Family: free for life"
  static let condition = "For as long as your family account stays active and we offer the service."

  /// Never shown unless the loaded plan is `founding`: while the plan is unknown, or any other plan, it stays hidden.
  static func isVisible(subscription: FamilySubscription?, isDismissed: Bool) -> Bool {
    subscription?.status == .founding && !isDismissed
  }

  /// `sessionDismissed` covers dismissals made since the last read; `dismissals` covers earlier launches.
  /// Both are checked against the plan's own family, so another family's dismissal never hides this banner.
  static func isVisible(
    subscription: FamilySubscription?,
    dismissals: FoundingBannerDismissals,
    sessionDismissed: Set<String>
  ) -> Bool {
    guard let subscription else { return false }
    let id = subscription.familyUnitId
    let isDismissed = sessionDismissed.contains(id) || dismissals.isDismissed(familyUnitId: id)
    return isVisible(subscription: subscription, isDismissed: isDismissed)
  }

  let onDismiss: () -> Void

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: "heart.fill")
        .font(.brand(.subheadline))
        .foregroundStyle(Color.Surface.onBrandTint)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text(Self.title)
          .font(.brand(.subheadline, weight: .semibold))
        Text(Self.condition)
          .font(.brand(.caption))
      }
      .foregroundStyle(Color.Surface.onBrandTint)
      .accessibilityElement(children: .combine)
      Spacer()
      Button(action: onDismiss) {
        Image(systemName: "xmark")
          .font(.brand(.subheadline))
          .foregroundStyle(Color.Surface.onBrandTint)
          .frame(minWidth: 44, minHeight: 44)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(String(localized: "Dismiss founding family banner"))
    }
    .padding(.vertical, 4)
    .padding(.horizontal)
    .background(Color.Surface.brandTint)
    .overlay(alignment: .bottom) {
      Rectangle().fill(Color.Surface.brandTintBorder).frame(height: 1)
    }
  }
}

/// Remembers, per family, that the banner was dismissed. Per family so a parent in two families sees it for each.
struct FoundingBannerDismissals {
  var defaults: UserDefaults = .standard

  func isDismissed(familyUnitId: String) -> Bool {
    defaults.bool(forKey: Self.key(familyUnitId))
  }

  func dismiss(familyUnitId: String) {
    defaults.set(true, forKey: Self.key(familyUnitId))
  }

  private static func key(_ familyUnitId: String) -> String { "foundingBannerDismissed.\(familyUnitId)" }
}
