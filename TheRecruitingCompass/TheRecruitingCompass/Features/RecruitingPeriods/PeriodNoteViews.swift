import SwiftUI

/// A note about the school's recruiting period, with a way to the explainer. It only informs: nothing waits on it.
/// Mirrors web `PeriodNote.vue`.
struct PeriodNoteBanner: View {
  let text: String

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Image(systemName: "info.circle.fill")
          .foregroundStyle(Color.warningOrange)
          .accessibilityHidden(true)
        Text(verbatim: text)
          .font(.brand(.subheadline))
          .foregroundStyle(Color.primary)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityIdentifier("periodNote")
      }
      RecruitingPeriodsLink()
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.warningOrange.opacity(0.12))
    .clipShape(.rect(cornerRadius: 10))
  }
}

/// Opens "Recruiting periods explained" over the current screen, so whatever is being written stays put.
struct RecruitingPeriodsLink: View {
  @State private var isShowing = false

  var body: some View {
    Button {
      isShowing = true
    } label: {
      Text("See what each period means")
        .font(.brand(.subheadline, weight: .semibold))
        .underline()
        .multilineTextAlignment(.leading)
        .frame(minHeight: 44)
    }
    // Borderless keeps the tap on the words inside a list or form row.
    .buttonStyle(.borderless)
    .foregroundStyle(Color.accentPrimary)
    .sheet(isPresented: $isShowing) {
      NavigationStack {
        HelpSectionDetailView(section: .recruitingPeriods)
          .toolbar {
            ToolbarItem(placement: .cancellationAction) {
              Button("Done") { isShowing = false }
            }
          }
      }
    }
  }
}

/// Reads what a note needs for the school on screen, whenever the school or athlete changes.
private struct PeriodNoteLoader: ViewModifier {
  let model: PeriodNoteViewModel
  let schoolId: String?

  @Environment(\.periodNoteService) private var service
  @Environment(FamilyManager.self) private var familyManager: FamilyManager?

  private var source: PeriodAthleteSource {
    if let source = service.athleteSource { return source }
    guard let familyManager else { return .athlete(userId: nil) }
    let user = AuthManager.shared.user
    return .resolve(
      role: user?.role, ownId: user?.id, selectedAthleteUserId: familyManager.selectedAthlete?.userId,
      membership: familyManager.membership, didFamilyReadFail: familyManager.didLastReadFail)
  }

  func body(content: Content) -> some View {
    let key = PeriodNoteKey(source: source, schoolId: schoolId)
    content.task(id: key) { await model.load(key, using: service) }
  }
}

extension View {
  func loadsPeriodNote(_ model: PeriodNoteViewModel, schoolId: String?) -> some View {
    modifier(PeriodNoteLoader(model: model, schoolId: schoolId))
  }
}
