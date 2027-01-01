#if DEBUG
import SwiftUI

/// Debug-only launch target (`--recruiting-period-gallery <scenario>`): the school page's real recruiting period card
/// and view model over made-up athletes on a fixed day, so UI tests see what each case renders without signing in.
/// Compiled out of Release.
struct RecruitingPeriodCardGalleryApp: App {
  var body: some Scene {
    WindowGroup { RecruitingPeriodCardGalleryView() }
  }
}

private struct RecruitingPeriodCardGalleryView: View {
  struct Scenario {
    var division: String? = "D1"
    var sport: String? = "Baseball"
    var gender: String? = "male"
    var day = "2026-12-29"
    var failsFirstLoad = false
  }

  private static let scenarios: [String: Scenario] = [
    "d1": Scenario(),
    "d2": Scenario(division: "D2"),
    "d3": Scenario(division: "D3"),
    "no-sport": Scenario(sport: nil),
    "unknown-gender": Scenario(sport: "Basketball", gender: nil),
    "football": Scenario(sport: "Football"),
    "womens-basketball-july": Scenario(sport: "Basketball", gender: "female", day: "2027-07-10"),
    "failure": Scenario(failsFirstLoad: true)
  ]

  private let scenario: Scenario
  @State private var model: RecruitingPeriodCardViewModel
  @State private var athleteId = "first"
  @State private var showsDetails = false
  @State private var pulls = 0

  init() {
    let name = LaunchEnvironment.recruitingPeriodGalleryScenario(arguments: ProcessInfo.processInfo.arguments)
    let scenario = name.flatMap { Self.scenarios[$0] } ?? Scenario()
    self.scenario = scenario
    _model = State(initialValue: RecruitingPeriodCardViewModel(
      preferenceService: GalleryPreferences(scenario: scenario),
      makeContactWindowService: { ContactWindowServiceImpl(fetch: { [] }) }
    ))
  }

  var body: some View {
    ScrollView {
      VStack(spacing: 12) {
        Text(verbatim: "Pulls: \(pulls)")
        HStack {
          Button("First athlete") { athleteId = "first" }
          Button("Second athlete") { athleteId = "second" }
        }
        RecruitingPeriodCard(
          model: model,
          source: .athlete(userId: athleteId),
          division: scenario.division,
          now: DateFormatting.parseDateOnly(scenario.day) ?? .now,
          onRetry: {},
          onUpdateDetails: { showsDetails = true }
        )
      }
      .padding()
    }
    .background(Color.Surface.background)
    // Like the school page: the refresh redraws the page, then reads the athlete.
    .refreshableToCompletion {
      pulls += 1
      try? await Task.sleep(for: .milliseconds(500))
      await model.load(.athlete(userId: athleteId))
    }
    .alert("Athlete details", isPresented: $showsDetails) {}
  }
}

/// The second athlete plays softball, so a switch is visible. With `failsFirstLoad`, only the first read fails.
private final class GalleryPreferences: PreferenceManaging, @unchecked Sendable {
  private let scenario: RecruitingPeriodCardGalleryView.Scenario
  private let lock = NSLock()
  private var hasFailed = false

  init(scenario: RecruitingPeriodCardGalleryView.Scenario) {
    self.scenario = scenario
  }

  func fetchPreferences<T: Codable>(category: PreferenceCategory, userId: String?) async throws -> T? {
    let fails = lock.withLock {
      defer { hasFailed = true }
      return scenario.failsFirstLoad && !hasFailed
    }
    if fails { throw URLError(.notConnectedToInternet) }
    var details = PlayerDetails.default
    details.primarySport = userId == "second" ? "Softball" : scenario.sport
    details.gender = userId == "second" ? "female" : scenario.gender
    details.graduationYear = 2029
    return details as? T
  }

  func savePreferences<T: Codable>(category: PreferenceCategory, userId: String?, data: T) async throws -> T { data }

  func deletePreferences(category: PreferenceCategory) async throws {}
}
#endif
