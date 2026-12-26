import Foundation
import Testing
@testable import TheRecruitingCompass

struct RecommendationLetterTests {
  private let now = LetterDate.date(from: "2026-12-23")!.addingTimeInterval(20 * 3600)

  @Test(arguments: [
    ("2026-12-22", LetterDeadline.overdue), ("2026-12-23", .dueSoon), ("2026-12-30", .dueSoon), ("2026-12-31", .ok)
  ])
  func deadlineCountsWholeDays(due: String, expected: LetterDeadline) {
    #expect(RecommendationLetter.mock(due: due).deadline(now: now) == expected)
  }

  @Test(arguments: [LetterStatus.received, .submitted])
  func aLetterAlreadyInHandIsNeverLate(status: LetterStatus) {
    #expect(RecommendationLetter.mock(status: status, due: "2026-01-01").deadline(now: now) == .ok)
  }

  @Test func noDueDateIsOK() {
    #expect(RecommendationLetter.mock().deadline(now: now) == .ok)
  }

  @Test func decodesARowWithOnlyTheRequiredColumns() throws {
    let json = Data(#"{"id":"a","writer_name":"Coach Lee","status":null,"due_date":null,"user_id":"u"}"#.utf8)
    let letter = try JSONDecoder().decode(RecommendationLetter.self, from: json)
    #expect(letter.writerName == "Coach Lee")
    #expect(letter.status == .notRequested)
  }

  @Test func aStatusThisBuildDoesntKnowIsNotSentBack() throws {
    let json = Data(#"{"id":"a","writer_name":"Coach Lee","status":"declined"}"#.utf8)
    let letter = try JSONDecoder().decode(RecommendationLetter.self, from: json)
    #expect(letter.status == .unknown)
    #expect(try encoded(.init(draft: .init(letter)))["status"] == nil)
  }

  @Test func emptyFieldsAreSentAsNull() throws {
    var draft = RecommendationLetterDraft()
    draft.writerName = "  Coach Lee "
    let body = try encoded(.init(draft: draft, owner: .init(userId: "u", familyUnitId: "f")))
    #expect(body["writer_name"] as? String == "Coach Lee")
    #expect(body["status"] as? String == "requested")
    #expect(body["user_id"] as? String == "u")
    #expect(body["family_unit_id"] as? String == "f")
    for key in ["requested_date", "due_date", "received_date", "writer_title", "writer_email", "relationship", "notes"] {
      #expect(body[key] is NSNull, "\(key) must be an explicit null")
    }
  }

  @Test func anUpdateKeepsTheOwnerAndTheDays() throws {
    let body = try encoded(.init(draft: .init(.mock(requested: "2026-12-01", due: "2027-01-15"))))
    #expect(body["user_id"] == nil)
    #expect(body["family_unit_id"] == nil)
    #expect(body["schools_submitted_to"] == nil)
    #expect(body["requested_date"] as? String == "2026-12-01")
    #expect(body["due_date"] as? String == "2027-01-15")
  }

  @Test func savingNeedsANameAndAnyEmailMustBeValid() {
    var draft = RecommendationLetterDraft()
    #expect(!draft.canSave)
    draft.writerName = "  "
    #expect(!draft.canSave)
    draft.writerName = "Coach Lee"
    #expect(draft.canSave)
    draft.writerEmail = "nope"
    #expect(!draft.canSave)
    draft.writerEmail = "lee@example.com"
    #expect(draft.canSave)
  }

  private func encoded(_ payload: RecommendationLetterPayload) throws -> [String: Any] {
    try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(payload)) as? [String: Any])
  }
}
