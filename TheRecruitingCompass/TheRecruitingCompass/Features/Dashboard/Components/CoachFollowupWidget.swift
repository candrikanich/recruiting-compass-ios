import SwiftUI

struct CoachFollowupWidget: View {
  @Environment(FeatureFlagStore.self) private var featureFlags: FeatureFlagStore?
  let coaches: [Coach]
  /// All coaches tracked across the family's schools (unfiltered) — distinguishes
  /// "no coaches yet" from "caught up" for the empty-state CTA, mirroring web's
  /// `allCoachesData` (see `CoachFollowupWidget.vue`).
  let allCoaches: [Coach]
  let schools: [School]
  /// Totals when `coaches` is only the first page of the follow-up list and `allCoaches` isn't loaded (the summary
  /// RPC). nil counts the arrays, as the per-table reads fill them completely.
  var followupTotal: Int?
  var coachTotal: Int?
  var familyUnitId: String?
  var userId: String = ""
  /// Reload the dashboard after a send so the just-contacted coach drops off this list.
  var onCoachContacted: (() -> Void)?

  @State private var quickCommContext: QuickCommunicationContext?
  @State private var didSendFromQuickComm = false
  @State private var profileCoachId: String?
  @State private var isShowingAllCoaches = false
  @State private var isShowingAddSchool = false
  @State private var isShowingAddCoach = false

  private var schoolNameMap: [String: String] { EntityNameLookup.schoolNameMap(from: schools) }

  /// What the detail screen may start from. Summary-built coaches and schools carry only the dashboard's columns;
  /// the detail view edits and caches whatever it is handed, so a partial row would save blank tags and notes.
  /// Handing it nothing makes it fetch the full row by id.
  static func detailSeed(
    coaches: [Coach], schools: [School], isPartial: Bool
  ) -> (coaches: [Coach], schools: [School]) {
    isPartial ? ([], []) : (coaches, schools)
  }

  /// Outreach reads social handles the summary doesn't carry, so a summary-built coach is swapped for the full row.
  /// If that read fails the listed coach still works: sending only needs its id, name, email, phone and school.
  static func coachForOutreach(
    _ listed: Coach, isPartial: Bool, fetch: (String) async -> Coach?
  ) async -> Coach {
    guard isPartial else { return listed }
    return await fetch(listed.id) ?? listed
  }

  private var needsFollowupCount: Int { followupTotal ?? coaches.count }

  private var emptyState: CoachFollowup.EmptyState? {
    CoachFollowup.emptyState(
      needsFollowupCount: needsFollowupCount, allCoachesCount: coachTotal ?? allCoaches.count,
      allSchoolsCount: schools.count
    )
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("Coaches needing follow-up")
          .font(.brand(.headline))
          .accessibilityAddTraits(.isHeader)
        Spacer()
        if needsFollowupCount > 0 {
          Text("\(needsFollowupCount)")
            .font(.brand(.caption, weight: .semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(Color.accentPrimary.opacity(0.15))
            .clipShape(Capsule())
        }
      }

      Divider()

      switch emptyState {
      case .followASchool, .addACoach:
        onboardingCTA
      case .allCaughtUp:
        VStack(alignment: .leading, spacing: 2) {
          Text("All caught up!")
            .font(.brand(.subheadline, weight: .semibold))
          Text("No coaches need immediate follow-up")
            .font(.brand(.caption))
            .foregroundStyle(Color.secondaryText)
        }
        .padding(.vertical)
      case nil:
        let visible = Array(coaches.prefix(5))
        VStack(spacing: 8) {
          ForEach(visible) { coach in
            CoachFollowupRow(
              coach: coach,
              schoolName: EntityNameLookup.schoolName(for: coach.schoolId, in: schoolNameMap),
              onEmail: { Task { await presentQuickComm(coach, channel: .email) } },
              onText: { Task { await presentQuickComm(coach, channel: .text) } },
              onProfile: { profileCoachId = coach.id },
              showsOutreach: featureFlags.isEnabled(.athleteMessages)
            )
            if coach.id != visible.last?.id { Divider() }
          }
        }

        if needsFollowupCount > 5 {
          Button {
            isShowingAllCoaches = true
          } label: {
            Text("View all \(needsFollowupCount) coaches")
              .font(.brand(.caption))
              .foregroundStyle(Color.accentPrimary)
          }
          .buttonStyle(.tapTarget)
        }
      }
    }
    .padding()
    .background(Color.Surface.card)
    .clipShape(.rect(cornerRadius: 12))
    .brandShadowSm()
    // Refresh AFTER the sheet fully dismisses (onDismiss), not mid-teardown — a refresh
    // fired before dismissal races the transition and its result is dropped. onSent only
    // flags that a send happened so a pure cancel doesn't trigger a needless reload.
    .sheet(item: $quickCommContext, onDismiss: {
      if didSendFromQuickComm {
        didSendFromQuickComm = false
        onCoachContacted?()
      }
    }) { context in
      QuickCommunicationView(context: context, onSent: { didSendFromQuickComm = true })
    }
    .sheet(item: Binding(
      get: { profileCoachId.map { CoachProfileRoute(id: $0) } },
      set: { profileCoachId = $0?.id }
    )) { route in
      let seed = Self.detailSeed(coaches: coaches, schools: schools, isPartial: followupTotal != nil)
      CoachDetailView(coachId: route.id, allCoaches: seed.coaches, allSchools: seed.schools)
    }
    .sheet(isPresented: $isShowingAllCoaches) {
      CoachesListView()
    }
    .sheet(isPresented: $isShowingAddSchool, onDismiss: { onCoachContacted?() }) {
      NewSchoolSheet(familyUnitId: familyUnitId, userId: userId)
    }
    .sheet(isPresented: $isShowingAddCoach, onDismiss: { onCoachContacted?() }) {
      NewCoachSheet(familyUnitId: familyUnitId, userId: userId)
    }
  }

  /// Empty state for fresh accounts: no coaches tracked yet, branched on whether any
  /// school is followed. Mirrors web's `CoachFollowupWidget.vue` onboarding CTA.
  @ViewBuilder
  private var onboardingCTA: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(schools.isEmpty ? "Start tracking your recruiting" : "Add your first coach")
        .font(.brand(.subheadline, weight: .semibold))
      Text(schools.isEmpty
           ? "Follow a school to get coach follow-up reminders"
           : "Add a coach to start getting follow-up reminders")
        .font(.brand(.caption))
        .foregroundStyle(Color.secondaryText)
      Button {
        if schools.isEmpty {
          isShowingAddSchool = true
        } else {
          isShowingAddCoach = true
        }
      } label: {
        Text(schools.isEmpty ? "Follow a school" : "Add a coach")
          .font(.brand(.caption, weight: .semibold))
      }
      .buttonStyle(.borderedProminent)
      .controlSize(.large)
    }
    .padding(.vertical)
  }

  @MainActor
  private func presentQuickComm(_ listed: Coach, channel: QuickCommunicationViewModel.SendChannel) async {
    let coach = await Self.coachForOutreach(listed, isPartial: followupTotal != nil) { id in
      try? await CoachesServiceImpl(supabaseManager: .shared).fetchCoach(id: id)
    }
    quickCommContext = QuickCommunicationContext(
      coach: coach,
      schoolName: EntityNameLookup.schoolName(for: coach.schoolId, in: schoolNameMap),
      channel: channel
    )
  }
}

/// Presents the Add Coach flow from Home. Saving shows the new
/// coach's detail in place of the form (web opens /coaches/:id); closing the sheet returns to the
/// dashboard.
struct NewCoachSheet: View {
  let familyUnitId: String?
  let userId: String
  /// Chosen when the form opens; the person can still pick another.
  var schoolId: String?

  @State private var navigationPath = NavigationPath()
  @State private var savedCoachId: String?
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack(path: $navigationPath) {
      if let savedCoachId {
        CoachDetailView(coachId: savedCoachId)
          .toolbar {
            ToolbarItem(placement: .cancellationAction) {
              Button("Done") { dismiss() }
            }
          }
      } else {
        AddCoachView(
          coachesService: CoachesServiceImpl(supabaseManager: .shared),
          familyUnitId: familyUnitId,
          userId: userId,
          navigationPath: $navigationPath,
          preselectedSchoolId: schoolId,
          locksPreselectedSchool: false,
          onSaved: { savedCoachId = $0.id }
        )
      }
    }
  }
}

/// Identifiable wrapper so a coach id can drive `.sheet(item:)`.
private struct CoachProfileRoute: Identifiable {
  let id: String
}

#Preview {
  ScrollView {
    let coaches = [
      Coach(id: "1", firstName: "Pat", lastName: "Rivera", email: "pat@u.edu",
            phone: "5551234567", schoolId: "s1", lastContactDate: nil,
            createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z"),
      Coach(id: "2", firstName: "Sam", lastName: "Lee", email: nil, phone: nil,
            schoolId: "s2", lastContactDate: "2026-01-01T00:00:00Z",
            createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z")
    ]
    CoachFollowupWidget(coaches: coaches, allCoaches: coaches, schools: [])
      .padding()
  }
}

#Preview("Onboarding — no schools") {
  CoachFollowupWidget(coaches: [], allCoaches: [], schools: [])
    .padding()
}

#Preview("Onboarding — no coaches") {
  let school = School(
    id: "s1", userId: "user-1", name: "State U", location: nil, city: nil, state: nil,
    division: nil, conference: nil, ranking: nil, isFavorite: false, website: nil,
    faviconUrl: nil, twitterHandle: nil, instagramHandle: nil, ncaaId: nil,
    status: "interested", statusChangedAt: nil, notes: nil, pros: [], cons: [],
    offerDetails: nil, academicInfo: nil, amenities: nil, coachingPhilosophy: nil,
    coachingStyle: nil, recruitingApproach: nil, communicationStyle: nil,
    successMetrics: nil, familyUnitId: "family-1", createdBy: nil, updatedBy: nil,
    createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z"
  )
  CoachFollowupWidget(coaches: [], allCoaches: [], schools: [school])
    .padding()
}
