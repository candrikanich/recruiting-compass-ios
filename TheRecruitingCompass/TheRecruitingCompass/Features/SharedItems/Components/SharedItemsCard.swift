import SwiftUI

/// Home's reminder that shared items are waiting; nothing when there are none.
struct SharedItemsCard: View {
  var inbox: SharedItemsInbox = .shared
  @Environment(FeatureFlagStore.self) private var flags: FeatureFlagStore?
  @Environment(\.openMoreSection) private var openMoreSection

  var body: some View {
    if Self.isShown(count: inbox.items.count, isShipped: inbox.isShipped, flags: flags) {
      Button { openMoreSection(.sharedItems) } label: {
        HStack(spacing: 12) {
          Image(systemName: MoreMenuSection.sharedItems.icon)
            .foregroundStyle(Color.accentPrimary)
            .accessibilityHidden(true)
          Text(Self.title(count: inbox.items.count))
            .font(.brand(.headline))
            .foregroundStyle(.primary)
            .multilineTextAlignment(.leading)
          Spacer(minLength: 8)
          Image(systemName: "chevron.right")
            .imageScale(.small)
            .foregroundStyle(Color.secondaryText)
            .accessibilityHidden(true)
        }
        .padding()
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background(Color.Surface.card)
        .clipShape(.rect(cornerRadius: 12))
        .brandShadowSm()
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("shared-items-card")
    }
  }

  static func isShown(count: Int, isShipped: Bool, flags: FeatureFlagStore?) -> Bool {
    count > 0 && isShipped && flags.isEnabled(.shareInbox)
  }

  static func title(count: Int) -> String {
    count == 1 ? String(localized: "1 shared item to review") : String(localized: "\(count) shared items to review")
  }
}
