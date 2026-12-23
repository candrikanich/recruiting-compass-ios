import SwiftUI

/// The quiet "Updated X ago" line. It sits above content that is swapped in place, so VoiceOver focus stays put.
struct DashboardCacheNoteView: View {
  let note: DashboardCacheNote?

  var body: some View {
    if let note {
      Label(note.text(), systemImage: note.refreshFailed ? "exclamationmark.arrow.triangle.2.circlepath" : "clock")
        .font(.brand(.footnote))
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(note.text())
        .accessibilityIdentifier("dashboardCacheNote")
    }
  }
}
