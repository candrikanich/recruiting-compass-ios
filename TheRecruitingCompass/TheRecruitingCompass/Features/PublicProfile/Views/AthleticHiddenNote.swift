import SwiftUI

/// Dismissible note on the public profile editor when the minors backfill hid athletic details (web#2172).
/// Copy matches web `ProfileSetup.vue`; the "turn them back on" wording names the toggle in Section Configuration.
struct AthleticHiddenNote: View {
    let viewModel: PublicProfileViewModel

    static let message = String(
        localized: """
        Athletic details and social links are now hidden by default on public profiles for athletes under 18, \
        and this has been applied to this profile. To show them again, turn on “Athletic details and social \
        links” under Section Configuration.
        """
    )

    /// Brand.red600 alone is 3.6:1 on the dark card (fails AA at caption size); red400 clears 4.5:1 there.
    static let errorTextColor = Color(light: Color.Brand.red600, dark: Color(hex: "f87171"))

    var body: some View {
        if viewModel.showAthleticNotice {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "info.circle")
                        .foregroundStyle(Color.Text.muted)
                        .accessibilityHidden(true)
                    Text(Self.message)
                        .font(.brand(.footnote))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("athletic-hidden-notice-text")
                    Button {
                        Task { await viewModel.dismissAthleticNotice() }
                    } label: {
                        Image(systemName: "xmark")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .disabled(viewModel.isDismissingAthleticNotice || viewModel.isReadOnly)
                    .accessibilityIdentifier("athletic-hidden-notice-dismiss")
                    .accessibilityLabel(String(localized: "Dismiss note"))
                }
                if let error = viewModel.athleticNoticeError {
                    Text(error)
                        .font(.brand(.caption))
                        .foregroundStyle(Self.errorTextColor)
                        .accessibilityIdentifier("athletic-hidden-notice-error")
                }
            }
            .padding(.leading, 16)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.Surface.card)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .accessibilityElement(children: .contain)
        }
    }
}
