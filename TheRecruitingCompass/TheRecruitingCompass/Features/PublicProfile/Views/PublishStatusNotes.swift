import SwiftUI

/// Notes under the Published toggle: why an unpublish failed, and that a read-only plan hides the profile.
struct PublishStatusNotes: View {
    let publishError: String?
    let isReadOnly: Bool

    var body: some View {
        if let publishError {
            Text(publishError)
                .font(.brand(.caption))
                .foregroundStyle(.red)
                .padding(.horizontal, 16)
                .accessibilityIdentifier("publicProfilePublishError")
        }
        if isReadOnly {
            Text(PublicProfileViewModel.lapsedNotice)
                .font(.brand(.caption))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
                .accessibilityIdentifier("publicProfileLapsedNotice")
        }
    }
}

/// Wraps the exported PDF's temp-file URL so it can drive a `.sheet(item:)`.
struct ExportedProfilePDF: Identifiable {
    let id = UUID()
    let url: URL
}
