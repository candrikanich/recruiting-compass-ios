import SwiftUI

/// Dashboard-style card showing the athlete's top-ranked priorities for the current
/// Timeline phase. Ported for parity with the web "What Matters Right Now" widget.
/// Tapping a row switches to the Tasks tab and reveals that item's phase card.
struct WhatMattersNowWidget: View {
  let items: [WhatMattersItem]
  /// `nil` when the school year isn't known.
  let phaseLabel: String?
  let onSelectTask: (String) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(phaseLabel.map { String(localized: "\($0) year priorities to focus on") }
        ?? String(localized: "Priorities to focus on"))
        .font(.brand(.subheadline))
        .foregroundStyle(Color.secondaryText)

      if items.isEmpty {
        Text(String(localized: "All tasks complete! Keep up the great work."))
          .font(.brand(.subheadline))
          .foregroundStyle(Color.secondaryText)
      } else {
        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
          Button(action: { onSelectTask(item.taskId) }) {
            HStack(alignment: .top, spacing: 8) {
              Text("\(index + 1)")
                .font(.brand(.caption, weight: .bold))
              VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                  .font(.brand(.subheadline, weight: .medium))
                Text(item.whyItMatters)
                  .font(.brand(.caption))
                  .foregroundStyle(Color.secondaryText)
                  .lineLimit(2)
              }
            }
          }
          .buttonStyle(.plain)
        }
      }
    }
  }
}
