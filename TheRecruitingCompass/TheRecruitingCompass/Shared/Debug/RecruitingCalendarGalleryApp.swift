#if DEBUG
import SwiftUI

/// Debug-only launch target (`--recruiting-calendar-gallery <scenario>`): the real `RecruitingCalendarWidget` for a
/// made-up athlete on a fixed day, so UI tests see what each profile renders without signing in. The buttons change
/// the profile under the live widget, as a family switch or a profile edit does. Compiled out of Release.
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
    var familyUnitId: String? = "family-a"
    var graduationYear: Int?
    var day = "2027-01-08"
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
    "unknown-gender-loading": Profile(sport: "Lacrosse", gender: nil, familyUnitId: nil),
    "football-loading": Profile(sport: "Football", familyUnitId: nil),
    "mens-volleyball": Profile(sport: "Volleyball"),
    "beach-volleyball": Profile(sport: "Beach Volleyball", gender: "female"),
    "womens-basketball-july": Profile(sport: "Basketball", gender: "female", day: "2027-07-10"),
    "womens-basketball-senior": Profile(sport: "Basketball", gender: "female", graduationYear: 2027, day: "2026-09-15"),
    "womens-basketball-junior": Profile(sport: "Basketball", gender: "female", graduationYear: 2028, day: "2026-09-15"),
    "mens-lacrosse-september": Profile(sport: "Lacrosse", day: "2026-09-15"),
    "softball-august": Profile(sport: "Softball", gender: "female", day: "2026-08-15"),
    "freshman": Profile(graduationYear: 2030),
    "after-season": Profile(day: "2027-08-10"),
    "d3-after-season": Profile(division: .d3, day: "2027-08-10")
  ]

  @State private var profile: Profile

  init() {
    let name = LaunchEnvironment.recruitingCalendarGalleryScenario(arguments: ProcessInfo.processInfo.arguments)
    _profile = State(initialValue: name.flatMap { Self.profiles[$0] } ?? Profile())
  }

  var body: some View {
    ScrollView {
      VStack(spacing: 12) {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())]) {
          Button("First athlete") { profile.familyUnitId = "family-a" }
          Button("Second athlete") { profile.familyUnitId = "family-b" }
          Button("No family") { profile.familyUnitId = nil }
          Button("Play baseball") { profile.sport = "Baseball" }
          Button("Play lacrosse") { profile.sport = "Lacrosse" }
          Button("Play football") { profile.sport = "Football" }
          Button("Save gender") { profile.gender = "male" }
          Button("Clear gender") { profile.gender = nil }
        }

        RecruitingCalendarWidget(
          sport: profile.sport,
          gender: profile.gender,
          familyUnitId: profile.familyUnitId,
          division: profile.division,
          graduationYear: profile.graduationYear,
          now: DateFormatting.parseDateOnly(profile.day) ?? .now
        )
      }
      .padding()
    }
  }
}
#endif
