import SwiftUI

/// Dismissible note on the public profile editor when the minors backfill hid athletic details (web#2172).
/// Copy matches web `ProfileSetup.vue`; the "turn them back on" wording names the toggle in Section Configuration.
struct AthleticHiddenNote: View {
    let viewModel: PublicProfileViewModel

    static let message = String(
        localized: """
        Athletic details and social links are now hidden by default on public profiles for players under 18, \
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
                    .disabled(viewModel.isDismissingAthleticNotice)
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

#if DEBUG
/// Debug-only launch target (`--athletic-note-gallery`, optional `--athletic-note-dismiss-fails`, `--athletic-note-dismiss-slow`): the real note
/// bound to a real `PublicProfileViewModel` over a stub service, so UI tests and screenshots exercise the
/// same dismiss path without auth or a backend. Compiled out of Release.
struct AthleticHiddenNoteGalleryApp: App {
    var body: some Scene {
        WindowGroup { AthleticHiddenNoteGalleryView() }
    }
}

struct AthleticHiddenNoteGalleryView: View {
    @State private var viewModel: PublicProfileViewModel

    init() {
        let service = MockPublicProfileManaging()
        service.stubProfile = {
            var profile = PlayerProfile(
                id: "p1", userId: "u1", familyUnitId: "f1", hashSlug: "demo", isPublished: true,
                headerColor: "slate", showAthletic: false, createdAt: "", updatedAt: ""
            )
            profile.athleticHiddenNoticeAt = "2026-12-11T10:00:00Z"
            return profile
        }()
        if ProcessInfo.processInfo.arguments.contains("--athletic-note-dismiss-fails") {
            service.updateError = PublicProfileAPIError.server(500)
        }
        if ProcessInfo.processInfo.arguments.contains("--athletic-note-dismiss-slow") {
            service.onUpdateProfile = { try? await Task.sleep(for: .seconds(4)) }
        }
        _viewModel = State(initialValue: PublicProfileViewModel(service: service, authManager: AuthManager.shared))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            AthleticHiddenNote(viewModel: viewModel)
            Text("Section Configuration")
                .font(.brand(.headline))
            Spacer()
        }
        .padding()
        .background(Color.Surface.background)
        .task { await viewModel.load() }
    }
}
#endif
