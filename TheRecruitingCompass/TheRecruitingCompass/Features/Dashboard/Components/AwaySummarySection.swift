import SwiftUI

/// The "Since you were away" card wired to its view model; nothing when there is no summary.
struct AwaySummarySection: View {
  let viewModel: AwaySummaryViewModel

  @Environment(\.openMoreSection) private var openMoreSection
  @Environment(\.openCalendar) private var openCalendar

  var body: some View {
    if let summary = viewModel.summary {
      AwaySummaryCard(
        summary: summary,
        dismissFailed: viewModel.dismissFailed,
        onOpen: { line in
          RecordAnalytics.awaySummaryOpened(line)
          if let filter = line.calendarFilter {
            openCalendar(filter)
          } else {
            openMoreSection(line.destination)
          }
        },
        onDismiss: {
          RecordAnalytics.awaySummaryDismissed()
          Task {
            await viewModel.dismiss()
            AccessibilityNotification.Announcement(
              viewModel.dismissFailed ? AwaySummaryCard.dismissFailedText : String(localized: "Summary dismissed")
            ).post()
          }
        }
      )
      .onAppear { RecordAnalytics.awaySummaryShown(summary) }
    }
  }
}

private struct RecordsHomeVisits: ViewModifier {
  let viewModel: AwaySummaryViewModel
  let athleteId: String?

  @Environment(\.scenePhase) private var scenePhase

  func body(content: Content) -> some View {
    content
      // Runs again each time Home reappears, so the counts drop after their list was visited.
      .task(id: athleteId) {
        await viewModel.homeAppeared(athleteId: athleteId)
      }
      .onChange(of: scenePhase) { _, phase in
        if phase == .active { Task { await viewModel.appBecameActive() } }
      }
  }
}

extension View {
  /// `athleteId` is nil until the family is known, and for a parent whose athlete has not joined: there is nobody's
  /// activity to count.
  func recordsHomeVisits(_ viewModel: AwaySummaryViewModel, athleteId: String?) -> some View {
    modifier(RecordsHomeVisits(viewModel: viewModel, athleteId: athleteId))
  }
}
