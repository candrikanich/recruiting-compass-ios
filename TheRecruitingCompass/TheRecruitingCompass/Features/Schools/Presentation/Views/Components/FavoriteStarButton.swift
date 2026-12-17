import SwiftUI

struct FavoriteStarButton: View {
  let isFavorite: Bool
  let action: () -> Void

  @State private var tapCount = 0

  /// Spoken after a tap, describing the state the tap is switching to.
  static func announcement(whenFavoriting willFavorite: Bool) -> String {
    willFavorite ? String(localized: "Added to favorites") : String(localized: "Removed from favorites")
  }

  var body: some View {
    Button {
      tapCount += 1
      AccessibilityNotification.Announcement(Self.announcement(whenFavoriting: !isFavorite)).post()
      action()
    } label: {
      Image(systemName: isFavorite ? "star.fill" : "star")
        .foregroundStyle(isFavorite ? .yellow : .gray)
        .symbolSwap(on: isFavorite)
        .accessibilityHidden(true)
    }
    .frame(width: 44, height: 44)
    .contentShape(Rectangle())
    .sensoryFeedback(.impact(weight: .light), trigger: tapCount)
    .accessibilityLabel(isFavorite ? String(localized: "Remove from favorites") : String(localized: "Add to favorites"))
    .accessibilityHint("Double tap to toggle favorite status")
    .accessibilityValue(isFavorite ? "Favorited" : "Not favorited")
    .accessibilityAddTraits(isFavorite ? [.isButton, .isSelected] : .isButton)
  }
}

#Preview {
  HStack(spacing: 20) {
    FavoriteStarButton(isFavorite: true) {}
    FavoriteStarButton(isFavorite: false) {}
  }
  .padding()
}
