import Foundation

struct StatusScoreBreakdown: Codable, Sendable {
  let taskCompletionRate: Double
  let interactionFrequencyScore: Double
  let coachInterestScore: Double
  let academicStandingScore: Double
}
