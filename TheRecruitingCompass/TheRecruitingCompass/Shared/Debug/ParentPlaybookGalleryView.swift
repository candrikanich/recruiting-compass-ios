#if DEBUG
import SwiftUI

/// Debug-only (`--home-widgets-gallery tip-…`): the app's real root, with a signed-in family set by hand and fixed
/// Parent Playbook answers, so UI tests see the card, its links and the Playbook without a backend. Compiled out of
/// Release.
struct ParentPlaybookGalleryView: View {
  enum Scenario: String {
    case schools = "tip-schools"
    case calendar = "tip-calendar"
    case templates = "tip-templates"
    case unknownLink = "tip-unknown-link"
    case noTip = "tip-none"
    /// The card's dismissal, the switch and the list's first load all fail.
    case failing = "tip-failing"
    case athlete = "tip-athlete"
    /// The Playbook screen itself on an athlete's account, which has no way to it.
    case athletePage = "tip-athlete-page"

    static func fromLaunchArguments() -> Scenario? {
      LaunchEnvironment.homeWidgetsGalleryScenario(arguments: ProcessInfo.processInfo.arguments)
        .flatMap(Scenario.init(rawValue:))
    }
  }

  @State private var isReady = false
  @State private var pendingPush: NotificationDestination?
  @State private var pendingNextUp: NextUpDestination?
  @State private var place = RootPlace(selection: .destination(.dashboard), morePath: [])
  @State private var featureFlags = FeatureFlagStore()
  @State private var entitlements = EntitlementStore()

  let scenario: Scenario

  var body: some View {
    // Not a `Group`: empty, it would never appear.
    ZStack {
      if isReady, scenario == .athletePage {
        NavigationStack { ParentPlaybookView() }
      } else if isReady {
        AdaptiveRootContent(pendingPushDestination: $pendingPush, pendingNextUp: $pendingNextUp, place: $place)
      }
    }
    .environment(AuthManager.shared)
    .environment(FamilyManager.shared)
    .environment(featureFlags)
    .environment(entitlements)
    .onAppear {
      guard !isReady else { return }
      fill()
      isReady = true
    }
  }

  private func fill() {
    ParentPlaybookServices.current = GalleryParentPlaybookService(scenario: scenario)
    let parent = member("gallery-parent", role: "parent")
    let athlete = member("gallery-athlete", role: "player")
    let family = FamilyManager.shared
    family.currentMember = scenario == .athlete || scenario == .athletePage ? athlete : parent
    family.familyMembers = [parent, athlete]
    family.selectedAthleteId = athlete.id
  }

  private func member(_ id: String, role: String) -> FamilyMember {
    FamilyMember(id: id, userId: id, familyUnitId: "gallery-family", role: role, addedAt: nil, user: nil)
  }
}

@MainActor
private final class GalleryParentPlaybookService: ParentPlaybookManaging {
  nonisolated deinit {}

  private let scenario: ParentPlaybookGalleryView.Scenario
  private var isDismissed = false
  private var isOn = true
  private var listReads = 0

  init(scenario: ParentPlaybookGalleryView.Scenario) {
    self.scenario = scenario
  }

  private static let schools = ParentTip(
    id: "school-fit", body: "Start with fit. Ask what a good day at this school looks like.",
    link: .init(label: "See your schools", to: "/schools"))
  private static let calendar = ParentTip(
    id: "watch-the-people", body: "Notice how the coaches treat their athletes.",
    link: .init(label: "See your calendar", to: "/calendar"))
  private static let templates = ParentTip(
    id: "athlete-leads", body: "Coaches want to hear from your athlete.",
    link: .init(label: "See message templates", to: "/settings/communication-templates"))
  private static let unknown = ParentTip(
    id: "future-tip", body: "A tip from a newer server.", link: .init(label: "Open the new page", to: "/new-page"))

  func tip(athleteId: String, today: String) async throws -> ParentTip? {
    // Even asked for an athlete's account, this would answer: the app has to be what keeps the card away.
    guard isOn, !isDismissed else { return nil }
    return switch scenario {
    case .calendar: Self.calendar
    case .templates: Self.templates
    case .unknownLink: Self.unknown
    case .noTip: nil
    case .schools, .failing, .athlete, .athletePage: Self.schools
    }
  }

  func dismiss(tipId: String) async throws {
    if scenario == .failing { throw ParentPlaybookError.server(500) }
    isDismissed = true
  }

  func tipsOn() async throws -> Bool { isOn }

  func setTipsOn(_ tipsOn: Bool) async throws {
    if scenario == .failing { throw ParentPlaybookError.server(500) }
    isOn = tipsOn
  }

  func allTips() async throws -> [ParentTip] {
    listReads += 1
    if scenario == .failing, listReads == 1 { throw ParentPlaybookError.server(404) }
    return [Self.schools, Self.templates, Self.calendar, Self.unknown]
  }
}
#endif
