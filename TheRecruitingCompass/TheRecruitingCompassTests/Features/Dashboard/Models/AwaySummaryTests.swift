import Foundation
import Testing
@testable import TheRecruitingCompass

@Suite("Since you were away")
struct AwaySummaryTests {
  private func summary(_ count: Int, since: String = "2026-12-02T17:00:00Z") -> AwaySummary {
    AwaySummary(
      awaySince: since, coachEmails: count, familyInteractions: count, events: count, deadlines: count,
      offerDeadlines: count)
  }

  @Test("a count of zero has no line")
  func zeroes() {
    #expect(summary(0).happened.isEmpty)
    #expect(summary(0).comingUp.isEmpty)
  }

  @Test("words one and many as web does")
  func wording() {
    #expect(summary(1).happened.map(\.text) == ["1 new forwarded email to review", "1 interaction logged by your family"])
    #expect(summary(1).comingUp.map(\.text) == ["1 event", "1 deadline", "1 offer to answer"])
    #expect(summary(3).happened.map(\.text) == ["3 new forwarded emails to review", "3 interactions logged by your family"])
    #expect(summary(3).comingUp.map(\.text) == ["3 events", "3 deadlines", "3 offers to answer"])
  }

  @Test("each line opens the list that holds what it counts, on a screen that exists")
  func destinations() {
    let lines = summary(1).happened + summary(1).comingUp
    #expect(lines.map(\.destination) == [.inboundDrafts, .activity, .calendar, .calendar, .offers])
    // Calendar opens showing only what was counted.
    #expect(lines.map(\.calendarFilter) == [nil, nil, .events, .deadlines, nil])
    for line in lines {
      #expect(AppDestination(rawValue: line.destination.rawValue) != nil)
    }
  }

  @Test("reads the server's date with or without fractions, and leaves out one it can't read")
  func lastHere() {
    let expected = summary(1).lastHere
    #expect(expected != nil)
    #expect(summary(1, since: "2026-12-02T17:00:00.123456+00:00").lastHere == expected)
    #expect(summary(1, since: "soon").lastHere == nil)
  }
}
