import Foundation

extension DashboardViewModel {
  // MARK: - At-a-Glance Computed Properties

  var schoolsWithOffers: Int {
    guard let stats = stats else { return 0 }
    // Clamp to schoolCount so orphan offers (offer without a tracked school) can't exceed 100%.
    return min(stats.schoolsWithOffers, stats.schoolCount)
  }

  var schoolsWithOffersPercentage: String {
    guard let stats = stats, stats.schoolCount > 0 else { return "0%" }
    let percentage = Double(schoolsWithOffers) / Double(stats.schoolCount)
    return percentage.formatted(.percent.precision(.fractionLength(0)))
  }

  var interactionsThisMonth: Int {
    stats?.interactionsThisMonth ?? 0
  }

  var daysUntilGraduation: Int? {
    guard let year = graduationYear else { return nil }
    return GradeLevelHelper.daysUntilGraduation(graduationYear: year)
  }

  var daysUntilGraduationFormatted: String {
    guard let days = daysUntilGraduation else { return "--" }
    return "\(days)"
  }
}
