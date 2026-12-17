import SwiftUI

/// Inline confirmation that wipes in from the leading edge. Only a mask animates, so surrounding layout stays still;
/// Reduce Motion swaps the wipe for a fade.
struct SuccessRevealMessage: View {
  let text: String
  let spokenText: String

  @State private var isRevealed = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Text(text)
      .font(.brand(.subheadline, weight: .medium))
      .foregroundStyle(Color.successGreen)
      .padding(.vertical, 6)
      .mask(alignment: .leading) {
        Rectangle().scaleEffect(x: reduceMotion || isRevealed ? 1 : 0.001, anchor: .leading)
      }
      .opacity(!reduceMotion || isRevealed ? 1 : 0)
      .accessibilityLabel(spokenText)
      .onAppear {
        withAnimation(Motion.reveal) { isRevealed = true }
        // Low priority so it queues behind the "Task completed" announcement instead of cutting it off.
        var announcement = AttributedString(spokenText)
        announcement.accessibilitySpeechAnnouncementPriority = .low
        AccessibilityNotification.Announcement(announcement).post()
      }
  }
}
