import SwiftUI

/// What a parent agrees to by inviting an athlete under 18. Mirrors the web invite form's wording.
struct InviteConsentNotice: View {
  @State private var presentedLegal: LegalDocument?

  static let wording = AttributedString(localized: """
    If this athlete is under 18, sending the invite means you're their parent or legal guardian, you consent to their \
    use of The Recruiting Compass, and you agree to the [Terms](legal:terms) and [Privacy Policy](legal:privacy) on \
    their behalf.
    """)

  static func document(for url: URL) -> LegalDocument? {
    switch url.absoluteString {
    case "legal:terms": .termsOfService
    case "legal:privacy": .privacyPolicy
    default: nil
    }
  }

  var body: some View {
    Text(Self.wording)
      .font(.brand(.footnote))
      .foregroundStyle(.secondary)
      .tint(Color.accentPrimary)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
      .environment(\.openURL, OpenURLAction { url in
        presentedLegal = Self.document(for: url)
        return .handled
      })
      .sheet(item: $presentedLegal) { $0.view }
  }
}

#Preview {
  InviteConsentNotice()
    .padding()
}
