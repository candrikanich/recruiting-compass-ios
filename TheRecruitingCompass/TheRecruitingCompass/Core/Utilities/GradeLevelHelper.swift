import Foundation

/// Graduation year and grade-level helpers. Aligns with web `getGraduationYearOptions()`: current year through current+5.
enum GradeLevelHelper {
  /// Allowed graduation years for pickers: floor through calendarYear+5, where floor is the
  /// earliest class that hasn't graduated yet. The ceiling is pinned to the raw calendar year
  /// (not the pivoted floor) so it never exceeds web's canonical `currentYear...currentYear+5`
  /// range (`utils/graduationYears.ts`) — the shared signup API validates against that fixed
  /// ceiling, so a wandering upper bound here would get rejected server-side. This means the
  /// window is 6 years through June and 5 years from July through December, shrinking rather
  /// than sliding — an accepted trade-off vs. coordinating a matching web pivot. Age eligibility
  /// is enforced separately by the 13+ COPPA gate, not by this range.
  static var allowedGraduationYears: [Int] {
    allowedGraduationYears(referenceDate: Date.now)
  }

  /// Same as above with an explicit reference date (for testing month boundaries).
  ///
  /// Graduation lands June 1 (see `graduationDate`); by July the just-graduated class shouldn't
  /// still be offered as a pickable "expected" graduation year, so the floor rolls to next year
  /// starting July 1 — same pivot month as `calculateCurrentGrade`, kept in sync for consistency.
  static func allowedGraduationYears(referenceDate: Date) -> [Int] {
    // UTC, like web's getGraduationYearOptions(): the server validates against its own UTC clock, so a
    // local-time pivot would offer a year it rejects (400) for a few hours around Jul 1 / Jan 1.
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
    let year = calendar.component(.year, from: referenceDate)
    let month = calendar.component(.month, from: referenceDate)
    let floor = month >= 7 ? year + 1 : year
    return Array(floor...(year + 5))
  }

  /// Picker rows. With no year saved the first row is `nil`, so the picker never shows a year nobody chose. A saved
  /// year outside the allowed range (a class that just graduated) keeps its row: the selection needs one.
  static func graduationYearRows(saved: Int?, allowed: [Int] = allowedGraduationYears) -> [Int?] {
    guard let saved else { return [nil] + allowed }
    return allowed.contains(saved) ? allowed : ([saved] + allowed).sorted()
  }

  /// Returns current grade (9–12) for the given graduation year, using a July 1 roll pivot.
  /// Formula: 12 - (graduationYear - schoolYearEndYear), clamped to 9...12.
  static func calculateCurrentGrade(graduationYear: Int) -> Int {
    calculateCurrentGrade(graduationYear: graduationYear, referenceDate: Date.now)
  }

  /// Same as above with an explicit reference date (for testing month boundaries).
  ///
  /// July 1 roll pivot: during summer (July–August) an athlete is treated as the grade they are
  /// rising INTO, matching the recruiting cycle (e.g. NCAA D1 contact opens Aug 1 before junior
  /// year — a rising junior is recruited as a junior). June still counts the just-finished grade.
  /// Matches web `calculateCurrentGrade` in utils/gradeHelpers.ts.
  static func calculateCurrentGrade(graduationYear: Int, referenceDate: Date) -> Int {
    let calendar = Calendar.current
    let year = calendar.component(.year, from: referenceDate)
    let month = calendar.component(.month, from: referenceDate)
    let schoolYearEndYear = month >= 7 ? year + 1 : year
    let grade = 12 - (graduationYear - schoolYearEndYear)
    return min(12, max(9, grade))
  }

  /// Maps a grade level (9–12) to its phase label. Matches web `gradeToPhase` in
  /// server/utils/athletePhase.ts. Out-of-range grades default to "freshman".
  static func phase(forGrade grade: Int) -> String {
    switch grade {
    case 10: return "sophomore"
    case 11: return "junior"
    case 12: return "senior"
    default: return "freshman"
    }
  }

  /// Canonical graduation date for a class year: June 1 of the graduation year.
  /// Whole-day granularity is all the countdown needs, so the day-of-month is a
  /// deliberate, stable convention rather than a real per-school commencement date.
  static func graduationDate(graduationYear: Int, calendar: Calendar = .current) -> Date? {
    calendar.date(from: DateComponents(year: graduationYear, month: 6, day: 1))
  }

  /// Whole days from `referenceDate` to graduation (June 1 of `graduationYear`).
  /// Returns nil once graduation has passed, so callers show "--" instead of a negative count.
  static func daysUntilGraduation(
    graduationYear: Int,
    referenceDate: Date = .now,
    calendar: Calendar = .current
  ) -> Int? {
    guard let gradDate = graduationDate(graduationYear: graduationYear, calendar: calendar) else { return nil }
    let start = calendar.startOfDay(for: referenceDate)
    let end = calendar.startOfDay(for: gradDate)
    guard let days = calendar.dateComponents([.day], from: start, to: end).day, days >= 0 else { return nil }
    return days
  }
}
