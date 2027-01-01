import Foundation
import Observation
import OSLog
import SwiftUI

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "PeriodNoteViewModel")

/// Where a note's facts come from. Read only: a note never writes anything.
struct PeriodNoteService: Sendable {
  var athleteDetails: @Sendable (_ userId: String) async throws -> PlayerDetails?
  var schoolDivision: @Sendable (_ schoolId: String) async throws -> String?
  var now: @Sendable () -> Date = { .now }
  /// Set by the debug gallery and tests, which have no family to read the athlete from.
  var athleteSource: PeriodAthleteSource?

  static let live = PeriodNoteService(
    athleteDetails: { userId in
      try await PreferenceServiceImpl(supabaseManager: .shared)
        .fetchPreferences(category: .player, userId: userId)
    },
    schoolDivision: { schoolId in
      try await FamilyScopedQueries.fetchSchool(from: SupabaseManager.shared.client, id: schoolId).division
    }
  )
}

extension EnvironmentValues {
  @Entry var periodNoteService = PeriodNoteService.live
}

/// What a note is about.
struct PeriodNoteKey: Equatable {
  let source: PeriodAthleteSource
  let schoolId: String?
}

/// The athlete and school behind a screen's period note. Anything it couldn't read means no note, never a guess.
@Observable
@MainActor
final class PeriodNoteViewModel {
  nonisolated deinit {}

  private struct Facts {
    let schoolId: String
    let input: GuidanceInput
    let now: Date
  }

  private var facts: Facts?
  private var shownKey: PeriodNoteKey?
  private var latestRequest = 0

  func load(_ key: PeriodNoteKey, using service: PeriodNoteService) async {
    latestRequest += 1
    let request = latestRequest
    // A re-read keeps the note on screen; another athlete or school never borrows it.
    if key != shownKey { facts = nil }
    shownKey = key
    guard case .athlete(let userId?) = key.source, let schoolId = key.schoolId, !schoolId.isEmpty else {
      facts = nil
      return
    }
    do {
      async let division = service.schoolDivision(schoolId)
      let details = try await service.athleteDetails(userId)
      let input = GuidanceInput(
        division: try await division.flatMap(Division.init(rawValue:)), sport: details?.primarySport,
        gender: details?.gender, graduationYear: details?.graduationYear)
      // A slower answer for an earlier school or athlete must not replace a newer one.
      guard request == latestRequest, !Task.isCancelled else { return }
      facts = Facts(schoolId: schoolId, input: input, now: service.now())
    } catch {
      logger.error("Failed to load what a period note needs: \(error.localizedDescription)")
      guard request == latestRequest, !Task.isCancelled else { return }
      facts = nil
    }
  }

  /// Nil while the facts on hand are about another school.
  func outreachNote(schoolId: String?) -> String? {
    guard let facts, facts.schoolId == schoolId else { return nil }
    return PeriodGuidance.outreachNote(facts.input, day: RecruitingCalendar.localDay(of: facts.now))
  }

  func eventNote(schoolId: String?, type: EventType?, start: String?, end: String?) -> String? {
    guard let facts, facts.schoolId == schoolId else { return nil }
    return PeriodGuidance.eventNote(
      facts.input, type: type, start: start, end: end, today: RecruitingCalendar.localDay(of: facts.now))
  }
}
