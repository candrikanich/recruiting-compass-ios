#if DEBUG
import SwiftUI

/// Debug-only launch target (`--athletic-note-gallery`, optional `--athletic-note-dismiss-fails`,
/// `--athletic-note-dismiss-slow`, `--athletic-note-read-only`): the real note bound to a real `PublicProfileViewModel` over a stub service,
/// so UI tests and screenshots exercise the same dismiss path without auth or a backend. Compiled out of Release.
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
        let model = PublicProfileViewModel(service: service, authManager: AuthManager.shared)
        model.isReadOnly = ProcessInfo.processInfo.arguments.contains("--athletic-note-read-only")
        _viewModel = State(initialValue: model)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            AthleticHiddenNote(viewModel: viewModel)
            Text("Section configuration")
                .font(.brand(.headline))
            Spacer()
        }
        .padding()
        .background(Color.Surface.background)
        .task { await viewModel.load() }
    }
}
#endif
