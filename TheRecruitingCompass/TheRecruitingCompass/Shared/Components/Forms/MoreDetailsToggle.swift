import SwiftUI

/// Shows and hides a form's less-used fields. The fields' values live in the form's state, not in this
/// view, so folding never loses what was typed.
struct MoreDetailsToggle: View {
  @Binding var isExpanded: Bool
  /// Names of folded fields that already hold something, e.g. from college search.
  var filledIn: [String] = []
  var hasError = false

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Button {
        withAnimation(reduceMotion ? nil : .default) { isExpanded.toggle() }
      } label: {
        HStack {
          Text("More details")
            .font(.brand(.body))
            .fontWeight(.semibold)
          Spacer()
          Image(systemName: "chevron.down")
            .rotationEffect(.degrees(isExpanded ? 180 : 0))
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .foregroundStyle(Color.accentPrimary)
      .accessibilityLabel(String(localized: "More details"))
      .accessibilityValue(isExpanded ? String(localized: "Expanded") : String(localized: "Collapsed"))
      .accessibilityHint(note ?? "")
      .accessibilityIdentifier("more-details-toggle")

      if let note {
        Text(note)
          .font(.brand(.footnote))
          .foregroundStyle(hasError ? Color.errorRed : .secondary)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityHidden(true)
      }
    }
  }

  private var note: String? {
    Self.note(isExpanded: isExpanded, filledIn: filledIn, hasError: hasError)
  }

  static func note(isExpanded: Bool, filledIn: [String], hasError: Bool) -> String? {
    guard !isExpanded else { return nil }
    if hasError { return String(localized: "Something in here needs fixing.") }
    guard !filledIn.isEmpty else { return nil }
    return String(localized: "Filled in: \(filledIn.joined(separator: ", "))")
  }

  /// A field that was just unfolded can't take focus until it's on screen.
  static func afterUnfolding(_ moveToField: @escaping @MainActor () -> Void) {
    Task { @MainActor in
      try? await Task.sleep(for: .milliseconds(150))
      moveToField()
    }
  }
}

#Preview {
  @Previewable @State var isExpanded = false
  Form {
    MoreDetailsToggle(isExpanded: $isExpanded, filledIn: ["conference", "website"])
    MoreDetailsToggle(isExpanded: $isExpanded, hasError: true)
  }
}
