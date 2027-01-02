import SwiftUI

/// The area coach card wired to the school page's own data.
struct SchoolAreaCoachSection: View {
  let school: School
  let viewModel: SchoolDetailViewModel
  let model: AreaCoachViewModel
  let onOpenCoach: (String) -> Void
  let onAddCoach: () -> Void
  let onMessage: (Coach) -> Void

  @Environment(FamilyManager.self) private var familyManager

  var body: some View {
    AreaCoachCard(
      school: school,
      coaches: viewModel.coaches,
      isLoadingCoaches: viewModel.isAwaitingCoaches,
      model: model,
      familyUnitId: familyManager.resolvedFamilyUnitId,
      userId: viewModel.currentUserId,
      onChanged: { updated, coach in
        viewModel.school = updated
        // Shown at once; one added in the sheet isn't in the list yet.
        if let coach, !viewModel.coaches.contains(where: { $0.id == coach.id }) { viewModel.coaches.append(coach) }
        Task { await viewModel.loadCoaches() }
      },
      onRetryCoaches: { await viewModel.loadCoaches() },
      onOpenCoach: onOpenCoach,
      onAddCoach: onAddCoach,
      onMessage: onMessage)
  }
}
