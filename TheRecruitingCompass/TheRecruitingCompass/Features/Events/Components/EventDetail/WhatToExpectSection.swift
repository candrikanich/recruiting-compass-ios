import SwiftUI

/// How the day might go, closed until asked for. Mirrors web `EventWhatToExpect.vue`.
struct WhatToExpectSection: View {
  let guide: WhatToExpect.Guide
  @State private var isOpen = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var prompt: String {
    guard let sport = guide.sport?.lowercased() else { return String(localized: "See how the day might go") }
    return String(localized: "See how a \(sport) event might go")
  }

  var body: some View {
    Section {
      Text(verbatim: guide.formatNote)
        .font(.brand(.subheadline))
        .foregroundStyle(.secondary)
      Button {
        Motion.withMotion(Motion.expand, reduceMotion: reduceMotion) { isOpen.toggle() }
      } label: {
        HStack {
          Text(verbatim: prompt)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
          Image(systemName: "chevron.right")
            .font(.brand(.caption, weight: .semibold))
            .rotationEffect(.degrees(isOpen ? 90 : 0))
            .accessibilityHidden(true)
        }
        .frame(minHeight: 44)
      }
      .foregroundStyle(Color.accentPrimary)
      .accessibilityValue(isOpen ? String(localized: "Expanded") : String(localized: "Collapsed"))
      if isOpen {
        ForEach(guide.parts) { part in
          VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: part.title)
              .font(.brand(.body, weight: .medium))
            Text(verbatim: part.text)
              .font(.brand(.subheadline))
              .foregroundStyle(.secondary)
          }
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityElement(children: .combine)
        }
      }
    } header: {
      Text("What to expect")
    }
  }
}
