import SwiftUI

/// What a parent or guardian agrees to for an athlete, with the box they tick to agree. Holds no flow state, so
/// any screen that asks for this consent can use it.
struct GuardianConsentView: View {
  let athleteName: String
  @Binding var isAccepted: Bool
  let error: String?

  @State private var presentedLegal: LegalDocument?
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @ScaledMetric(relativeTo: .body) private var checkboxSize: CGFloat = 20

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("What you're agreeing to")
        .font(.brand(.headline))
        .accessibilityAddTraits(.isHeader)
      Text("Once you confirm, \(athleteName) can:")
      VStack(alignment: .leading, spacing: 4) {
        bullet("message college coaches")
        bullet("publish a recruiting profile that anyone with the link can view")
      }
      legalLinks
      checkbox
      if let error {
        Text(error)
          .font(.brand(.caption))
          .foregroundStyle(Color.errorRed)
      }
    }
    .font(.brand(.subheadline))
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(16)
    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(.separator)))
    .sheet(item: $presentedLegal) { $0.view }
  }

  private func bullet(_ text: LocalizedStringKey) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Text(verbatim: "•")
        .accessibilityHidden(true)
      Text(text)
    }
  }

  /// One line when it fits; stacked at large text sizes, so each link stays whole.
  @ViewBuilder
  private var legalLinks: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 4) { legalLinkParts }
      VStack(alignment: .leading, spacing: 0) { legalLinkParts }
    }
  }

  @ViewBuilder
  private var legalLinkParts: some View {
    Text("Read the")
    link("Terms", opens: .termsOfService)
    Text("and")
    HStack(spacing: 0) {
      link("Privacy Policy", opens: .privacyPolicy)
      Text(verbatim: ".")
        .accessibilityHidden(true)
    }
  }

  private func link(_ title: LocalizedStringKey, opens document: LegalDocument) -> some View {
    Button {
      presentedLegal = document
    } label: {
      Text(title)
        .underline()
        .foregroundStyle(Color.accentPrimary)
    }
    .buttonStyle(.plainTapTarget)
  }

  private var statement: String {
    String(localized: """
      I am \(athleteName)'s parent or legal guardian. I consent to their use of The Recruiting Compass, and I agree \
      to the Terms and Privacy Policy for myself and on their behalf.
      """)
  }

  /// At accessibility text sizes the box sits above the statement, which then has the full width.
  private var checkboxLayout: AnyLayout {
    dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
      : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))
  }

  @ViewBuilder
  private var checkbox: some View {
    Button {
      isAccepted.toggle()
    } label: {
      checkboxLayout {
        Image(systemName: isAccepted ? "checkmark.square.fill" : "square")
          .font(.system(size: checkboxSize))
          .foregroundStyle(isAccepted ? Color.accentPrimary : Color.iconGray)
        Text(statement)
          .multilineTextAlignment(.leading)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      .frame(minHeight: TapTargetButtonStyle.minimum)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    // Drawn as a checkbox, announced as a switch with its on/off state.
    .accessibilityRepresentation {
      Toggle(isOn: $isAccepted) { Text(statement) }
        .accessibilityHint(error ?? "")
        .accessibilityIdentifier("guardianConsent.toggle")
    }
  }
}

#Preview {
  @Previewable @State var isAccepted = false

  return ScrollView {
    GuardianConsentView(athleteName: "Alex Athlete", isAccepted: $isAccepted, error: nil)
      .padding()
  }
}
