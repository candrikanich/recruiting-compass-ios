#if DEBUG
import SwiftUI

/// Debug-only launch target (`--recruiting-calendar-gallery <scenario>`): the real `RecruitingCalendarWidget` for a
/// made-up athlete on a fixed day, so UI tests see what each profile renders without signing in. Compiled out of Release.
struct RecruitingCalendarGalleryApp: App {
  var body: some Scene {
    WindowGroup { RecruitingCalendarGalleryView() }
  }
}

private struct RecruitingCalendarGalleryView: View {
  private struct Profile {
    var sport: String? = "Baseball"
    var gender: String? = "male"
    var division: Division? = .d1
  }

  private static let profiles: [String: Profile] = [
    "d1": Profile(),
    "d3": Profile(division: .d3),
    "naia": Profile(division: .naia),
    "juco": Profile(division: .juco),
    "no-division": Profile(division: nil),
    "no-sport": Profile(sport: nil),
    "unknown-gender": Profile(sport: "Lacrosse", gender: nil),
    "football": Profile(sport: "Football"),
    "mens-volleyball": Profile(sport: "Volleyball"),
    "beach-volleyball": Profile(sport: "Beach Volleyball", gender: "female")
  ]

  private var profile: Profile {
    let name = LaunchEnvironment.recruitingCalendarGalleryScenario(arguments: ProcessInfo.processInfo.arguments)
    return name.flatMap { Self.profiles[$0] } ?? Profile()
  }

  var body: some View {
    ScrollView {
      RecruitingCalendarWidget(
        sport: profile.sport,
        gender: profile.gender,
        division: profile.division,
        now: DateFormatting.parseDateOnly("2027-01-08") ?? .now
      )
      .padding()
    }
  }
}
#endif
