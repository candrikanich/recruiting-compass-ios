import SwiftUI

struct FavoriteStarButton: View {
  let isFavorite: Bool
  let action: () -> Void

  @State private var awaitingChange = false

  /// Spoken once a tap has changed the star, describing the new state.
  static func announcement(whenFavoriting willFavorite: Bool) -> String {
    willFavorite ? String(localized: "Added to favorites") : String(localized: "Removed from favorites")
  }

  var body: some View {
    Button {
      awaitingChange = true
      action()
    } label: {
      Image(systemName: isFavorite ? "star.fill" : "star")
        .foregroundStyle(isFavorite ? .yellow : Color.iconGray)
        .symbolSwap(on: isFavorite)
        .accessibilityHidden(true)
    }
    .frame(width: 44, height: 44)
    .contentShape(Rectangle())
    .favoriteChangeFeedback(isFavorite: isFavorite, awaitingChange: $awaitingChange)
    .accessibilityLabel(isFavorite ? String(localized: "Remove from favorites") : String(localized: "Add to favorites"))
    .accessibilityHint("Double tap to toggle favorite status")
    .accessibilityValue(isFavorite ? "Favorited" : "Not favorited")
    .accessibilityAddTraits(isFavorite ? [.isButton, .isSelected] : .isButton)
  }
}

/// Haptic and VoiceOver announcement once a tapped star actually changes, not at tap time:
/// a tap ignored because a save is in flight stays silent instead of announcing the wrong state.
private struct FavoriteChangeFeedback: ViewModifier {
  let isFavorite: Bool
  @Binding var awaitingChange: Bool
  @State private var feedbackCount = 0

  func body(content: Content) -> some View {
    content
      .sensoryFeedback(.impact(weight: .light), trigger: feedbackCount)
      .onChange(of: isFavorite) { _, nowFavorite in
        guard awaitingChange else { return }
        awaitingChange = false
        feedbackCount += 1
        AccessibilityNotification.Announcement(FavoriteStarButton.announcement(whenFavoriting: nowFavorite)).post()
      }
  }
}

extension View {
  func favoriteChangeFeedback(isFavorite: Bool, awaitingChange: Binding<Bool>) -> some View {
    modifier(FavoriteChangeFeedback(isFavorite: isFavorite, awaitingChange: awaitingChange))
  }
}

#Preview {
  HStack(spacing: 20) {
    FavoriteStarButton(isFavorite: true) {}
    FavoriteStarButton(isFavorite: false) {}
  }
  .padding()
}
