import SwiftUI

/// iPad-regular-width sidebar for `SchoolDetailView` — status, quick actions, coaches, fit,
/// and attribution, matching web's `SchoolSidebar`. On compact widths `AdaptiveDetailLayout`
/// stacks this beneath the main content instead of showing a separate column.
struct SchoolDetailSidebar: View {
  let school: School
  let viewModel: SchoolDetailViewModel
  let onLogInteraction: () -> Void
  let onQuickComm: () -> Void
  let onManageCoaches: () -> Void
  let onAddCoach: () -> Void
  let onSelectCoach: (String) -> Void
  let onQuickCommunication: (QuickCommunicationContext) -> Void
  let coachCount: Int
  @Binding var coachTextReply: CoachTextReplyLaunch

  var body: some View {
    VStack(spacing: 24) {
      SchoolRecruitingStatusAndTierSection(
        currentStatus: SchoolStatus(rawValue: school.status) ?? .unknown,
        isUpdatingStatus: viewModel.isUpdatingStatus,
        onStatusChange: { await viewModel.updateStatus(to: $0) }
      )

      SchoolQuickActions(
        onLogInteraction: onLogInteraction,
        onQuickComm: onQuickComm,
        onManageCoaches: onManageCoaches,
        coachCount: coachCount
      )

      CoachTextReplyEntry(coaches: viewModel.coaches, schoolName: school.name, launch: $coachTextReply)

      SchoolCoachesPanel(
        coaches: viewModel.coaches,
        isLoading: viewModel.isLoadingCoaches,
        onSeeAll: onManageCoaches,
        onAddCoach: onAddCoach,
        onSelectCoach: onSelectCoach,
        schoolName: school.name,
        areaCoachId: school.areaCoachId,
        onQuickCommunication: onQuickCommunication
      )

      SchoolFitSection(
        personalFit: viewModel.personalFit,
        academicFit: viewModel.academicFit,
        isEnriching: viewModel.isEnriching,
        enrichError: viewModel.enrichError,
        onLookup: { Task { await viewModel.lookupAcademicData() } }
      )

      SchoolAttributionSection(
        createdBy: school.createdBy,
        createdAt: school.createdAt,
        updatedBy: school.updatedBy,
        updatedAt: school.updatedAt
      )
    }
  }
}
