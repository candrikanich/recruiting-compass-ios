import SwiftUI

/// "Since you were away": one line per thing that changed, each opening its list. Shown above Next up.
struct AwaySummaryCard: View {
  static var dismissFailedText: String { String(localized: "Couldn't dismiss that. Please try again.") }

  let summary: AwaySummary
  var dismissFailed = false
  let onOpen: (AwaySummary.Line) -> Void
  let onDismiss: () -> Void

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  private var comingUpTitle: String { String(localized: "Coming up in the next 14 days") }

  var body: some View {
    let happened = summary.happened
    let comingUp = summary.comingUp
    if !happened.isEmpty || !comingUp.isEmpty {
      let title = happened.isEmpty ? comingUpTitle : String(localized: "Since you were away")
      VStack(alignment: .leading, spacing: 0) {
        header(title: title, lastHere: happened.isEmpty ? nil : summary.lastHere)

        ForEach(happened) { row($0) }

        if !comingUp.isEmpty {
          if !happened.isEmpty {
            Text(comingUpTitle)
              .font(.brand(.subheadline, weight: .semibold))
              .accessibilityAddTraits(.isHeader)
              .padding(.top, 8)
          }
          comingUpRows(comingUp)
        }

        if dismissFailed {
          Text(Self.dismissFailedText)
            .font(.brand(.caption))
            .foregroundStyle(Color.errorRed)
        }
      }
      .padding()
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Color.Surface.card)
      .clipShape(.rect(cornerRadius: 12))
      .brandShadowSm()
      .accessibilityElement(children: .contain)
      .accessibilityLabel(title)
      .accessibilityIdentifier("away-summary")
    }
  }

  private func header(title: String, lastHere: String?) -> some View {
    HStack(alignment: .top) {
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
          .font(.brand(.headline))
          .accessibilityAddTraits(.isHeader)
        if let lastHere {
          Text("Last here \(lastHere)")
            .font(.brand(.caption))
            .foregroundStyle(Color.secondaryText)
        }
      }
      Spacer(minLength: 8)
      Button(action: onDismiss) {
        Image(systemName: "xmark")
          .font(.brand(.subheadline, weight: .semibold))
          .foregroundStyle(Color.secondaryText)
          .frame(width: 44, height: 44)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel("Dismiss summary")
      .padding(.top, -12)
      .padding(.trailing, -12)
    }
  }

  /// Side by side where they fit, one per line where they don't.
  @ViewBuilder
  private func comingUpRows(_ lines: [AwaySummary.Line]) -> some View {
    if dynamicTypeSize.isAccessibilitySize {
      ForEach(lines) { row($0) }
    } else {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 20) { ForEach(lines) { row($0).fixedSize() } }
        VStack(alignment: .leading, spacing: 0) { ForEach(lines) { row($0) } }
      }
    }
  }

  private func row(_ line: AwaySummary.Line) -> some View {
    Button { onOpen(line) } label: {
      HStack(spacing: 4) {
        Text(line.text)
          .multilineTextAlignment(.leading)
        Image(systemName: "chevron.right")
          .imageScale(.small)
          .accessibilityHidden(true)
      }
      .font(.brand(.subheadline, weight: .medium))
      .foregroundStyle(Color.accentPrimary)
      .frame(minHeight: 44)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("away-\(line.kind.rawValue)")
  }
}
