import SwiftUI

/// Shown to a parent wherever the app fills in a message to a coach. Mirrors web `ParentWritingWarning.vue`.
struct ParentWritingWarning: View {
  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Image(systemName: "exclamationmark.triangle.fill")
        .foregroundStyle(Color.warningOrange)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 4) {
        Text("This message should come from your athlete.")
          .font(.brand(.subheadline, weight: .semibold))
        Text("Coaches want to hear from the athlete, not a parent. Ask your athlete to write it and send it from their own account.")
          .font(.brand(.subheadline))
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(12)
    .background(Color.warningOrange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("parentWritingWarning")
  }
}
