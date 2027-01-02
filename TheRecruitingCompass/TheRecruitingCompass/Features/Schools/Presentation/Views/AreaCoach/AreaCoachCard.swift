import SwiftUI

/// The school page's "Who recruits your area" card.
struct AreaCoachCard: View {
  let school: School
  /// This school's coaches.
  let coaches: [Coach]
  let isLoadingCoaches: Bool
  let model: AreaCoachViewModel
  let familyUnitId: String?
  let userId: String?
  /// The school was saved, with the coach chosen; nil for a clear.
  let onChanged: (School, Coach?) -> Void
  let onRetryCoaches: () async -> Void
  let onOpenCoach: (String) -> Void
  let onAddCoach: () -> Void
  let onMessage: (Coach) -> Void

  @Environment(FeatureFlagStore.self) private var featureFlags: FeatureFlagStore?
  @State private var isChoosing = false
  @State private var askId: String?

  private var state: AreaCoachViewModel.CardState {
    AreaCoachViewModel.cardState(areaCoachId: school.areaCoachId, coaches: coaches, isLoading: isLoadingCoaches)
  }

  private var canMessage: Bool { featureFlags.isEnabled(.athleteMessages) }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("Who recruits your area")
        .font(.brand(.headline))
        .accessibilityAddTraits(.isHeader)
      switch state {
      case .saved(let coach): savedContent(coach)
      case .loading:
        Text("Loading your saved coach…")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
      case .unavailable:
        Text("You saved a coach here, but we couldn't load their details.")
          .font(.brand(.subheadline))
        linkButton("Try again", id: "areaCoachRetry") { Task { await onRetryCoaches() } }
      case .empty: emptyContent
      }
      if let failure = model.failure, !isChoosing {
        Text(failure)
          .font(.brand(.subheadline, weight: .medium))
          .foregroundStyle(Color.errorRed)
          .accessibilityIdentifier("areaCoachError")
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding()
    .background(Color.Surface.card)
    .clipShape(.rect(cornerRadius: 12))
    .brandShadowMd()
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("areaCoachCard")
    .task(id: school.areaCoachId) { await model.loadContacts(schoolId: school.id) }
    .sheet(isPresented: $isChoosing) {
      AreaCoachSheet(
        schoolId: school.id, saved: school.areaCoach, coaches: coaches, model: model,
        familyUnitId: familyUnitId, userId: userId
      ) { updated, coach in onChanged(updated, coach) }
    }
  }

  @ViewBuilder
  private func savedContent(_ coach: Coach) -> some View {
    Button { onOpenCoach(coach.id) } label: {
      Text("\(coach.fullName) recruits your area.")
        .font(.brand(.body, weight: .medium))
        .multilineTextAlignment(.leading)
        .frame(minHeight: 44)
    }
    .accessibilityIdentifier("areaCoachName")
    if let note = savedNote {
      Text(note)
        .font(.brand(.subheadline))
        .foregroundStyle(.secondary)
    }
    if canMessage, let saved = school.areaCoach, let step = model.nextStep(for: coach, saved: saved) {
      Text(step.why)
        .font(.brand(.subheadline))
      Button(step.action) { onMessage(coach) }
        .buttonStyle(.borderedProminent)
        .frame(minHeight: 44)
        .accessibilityIdentifier("areaCoachMessage")
    }
    linkButton("Change coach", id: "areaCoachChange") { choose() }
    linkButton("Clear", id: "areaCoachClear") {
      Task {
        guard let updated = await model.save(nil, schoolId: school.id) else { return }
        onChanged(updated, nil)
        AccessibilityNotification.Announcement(String(localized: "Area coach cleared")).post()
      }
    }
    .disabled(model.isSaving)
  }

  @ViewBuilder
  private var emptyContent: some View {
    Text("At many programs, one coach recruits each area. Check the staff page first. If it lists who recruits yours, save that coach.")
      .font(.brand(.subheadline))
    if let link = StaffPageLink(school: school) {
      Link(link.title, destination: link.url)
        .font(.brand(.subheadline, weight: .medium))
        .frame(minHeight: 44)
        .accessibilityIdentifier("areaCoachStaffPage")
    }
    Button("Save the coach") { choose() }
      .buttonStyle(.borderedProminent)
      .frame(minHeight: 44)
      .accessibilityIdentifier("areaCoachSave")
    if canMessage && model.isSchoolContacted == false { askContent }
  }

  @ViewBuilder
  private var askContent: some View {
    let askable = coaches.filter { $0.contactEmail != nil }
    Divider()
    Text("Not on the staff page? Send a short email to ask.")
      .font(.brand(.subheadline))
    if let asked = askable.first(where: { $0.id == askId }) ?? askable.first {
      if askable.count > 1 {
        Picker("Coach to ask", selection: Binding(get: { asked.id }, set: { askId = $0 })) {
          ForEach(askable) { Text($0.fullName).tag($0.id) }
        }
        .frame(minHeight: 44)
      }
      linkButton("Ask \(asked.firstName) by email", id: "areaCoachAsk") { onMessage(asked) }
    } else if !isLoadingCoaches {
      linkButton("Add a coach with an email address", id: "areaCoachAddWithEmail", action: onAddCoach)
    }
  }

  /// "Staff page · Jan 3, 2027"
  private var savedNote: String? {
    let source: String? = school.areaCoach?.source.map {
      switch $0 {
      case .coachReply: String(localized: "A coach told me")
      case .staffPage: String(localized: "Staff page")
      case .other: String(localized: "Another way")
      }
    }
    let day = school.areaCoachConfirmedOn.flatMap(DateFormatting.parseDateOnly)?
      .formatted(date: .abbreviated, time: .omitted)
    let parts = [source, day].compactMap { $0 }
    return parts.isEmpty ? nil : parts.joined(separator: " · ")
  }

  private func choose() {
    guard !model.writeGate.blocksWrite() else { return }
    isChoosing = true
  }

  private func linkButton(
    _ title: LocalizedStringKey, id: String, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Text(title)
        .font(.brand(.subheadline, weight: .medium))
        .multilineTextAlignment(.leading)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
    .accessibilityIdentifier(id)
  }
}
