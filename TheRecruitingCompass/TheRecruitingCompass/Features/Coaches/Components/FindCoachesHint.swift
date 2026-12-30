import SwiftUI

/// Says where a school lists its coaches, for someone who doesn't know one yet.
struct FindCoachesHint: View {
  let link: CoachSourceLink?

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(CoachSourceLink.hint)
        .font(.brand(.subheadline))
        .foregroundStyle(Color.secondaryText)
      if let link {
        Link(destination: link.url) {
          HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(link.title)
              .multilineTextAlignment(.leading)
            Image(systemName: "safari")
              .accessibilityHidden(true)
          }
          .font(.brand(.subheadline, weight: .medium))
          .frame(minHeight: 44)
          .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .tint(Color.accentPrimary)
        .accessibilityLabel(link.accessibilityLabel)
        .accessibilityIdentifier("find-coaches-link")
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("find-coaches")
  }
}

#Preview {
  Form {
    FindCoachesHint(link: nil)
  }
}
