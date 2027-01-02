import SwiftUI

/// "Mark as my area coach" and "Clear area coach" on the coach page.
struct AreaCoachMarking: ViewModifier {
  @Binding var isPresented: Bool
  let school: School?
  let model: AreaCoachViewModel
  let viewModel: CoachDetailViewModel
  let familyUnitId: String?

  @MainActor
  static func toggle(
    _ coach: Coach, school: School, model: AreaCoachViewModel, viewModel: CoachDetailViewModel,
    isMarking: Binding<Bool>
  ) {
    guard !viewModel.writeGate.blocksWrite() else { return }
    guard school.areaCoachId == coach.id else {
      isMarking.wrappedValue = true
      return
    }
    Task {
      if await model.save(nil, schoolId: school.id) == nil {
        if let failure = model.failure { viewModel.errorMessage = failure }
      } else {
        AccessibilityNotification.Announcement(String(localized: "Area coach cleared")).post()
      }
    }
  }

  func body(content: Content) -> some View {
    content.sheet(isPresented: $isPresented) {
      if let coach = viewModel.coach, let school {
        AreaCoachSheet(
          schoolId: school.id, saved: school.areaCoach, coaches: [coach], model: model,
          initialCoachId: coach.id, familyUnitId: familyUnitId, userId: viewModel.currentUserId
        ) { _, saved in
          AccessibilityNotification.Announcement(
            String(localized: "\(saved.fullName) saved as your area coach")).post()
        }
      }
    }
  }
}
