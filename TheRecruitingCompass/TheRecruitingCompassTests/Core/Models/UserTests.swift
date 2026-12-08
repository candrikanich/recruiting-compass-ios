import XCTest
@testable import TheRecruitingCompass

@MainActor
final class UserTests: XCTestCase {
  nonisolated deinit {}
  func testUserDecodingFromSupabaseResponse() throws {
    let json = """
    {
      "id": "12345678-1234-1234-1234-123456789012",
      "email": "user@example.com",
      "email_confirmed_at": "2024-01-15T10:30:00Z",
      "phone": null,
      "created_at": "2024-01-15T10:30:00Z",
      "updated_at": "2024-01-20T14:25:00Z"
    }
    """.data(using: .utf8)!

    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601

    let user = try decoder.decode(User.self, from: json)
    XCTAssertEqual(user.id, "12345678-1234-1234-1234-123456789012")
    XCTAssertEqual(user.email, "user@example.com")
    XCTAssertNotNil(user.emailConfirmedAt)
  }

  func testUserDecodesWithRole() throws {
    let json = """
    {
      "id": "123",
      "email": "test@example.com",
      "email_confirmed_at": "2024-01-01T00:00:00Z",
      "phone": null,
      "created_at": "2024-01-01T00:00:00Z",
      "updated_at": "2024-01-01T00:00:00Z",
      "role": "player"
    }
    """.data(using: .utf8)!

    let user = try JSONDecoder().decode(User.self, from: json)

    XCTAssertEqual(user.id, "123")
    XCTAssertEqual(user.email, "test@example.com")
    XCTAssertEqual(user.role, .player)
  }

  func testUserDecodesWithNullRole() throws {
    let json = """
    {
      "id": "123",
      "email": "test@example.com",
      "email_confirmed_at": null,
      "phone": null,
      "created_at": "2024-01-01T00:00:00Z",
      "updated_at": "2024-01-01T00:00:00Z",
      "role": null
    }
    """.data(using: .utf8)!

    let user = try JSONDecoder().decode(User.self, from: json)

    XCTAssertNil(user.role)
  }
}

// MARK: - analytics_opt_out (ios#653)

@MainActor
final class UserAnalyticsOptOutDecodingTests: XCTestCase {
  nonisolated deinit {}
  private func decode(extra: String) throws -> User {
    let json = """
    {"id":"1","email":"a@b.co","created_at":"2026-01-01T00:00:00Z","updated_at":"2026-01-01T00:00:00Z"\(extra)}
    """
    return try JSONDecoder().decode(User.self, from: Data(json.utf8))
  }

  func testMissingColumn_decodesAsNilAndDoesNotShareAnalytics() throws {
    let user = try decode(extra: "")
    XCTAssertNil(user.analyticsOptOut)
    XCTAssertFalse(user.sharesAnalytics, "unknown setting must not read as consent")
  }

  func testTrue_optsOut() throws {
    let user = try decode(extra: ",\"analytics_opt_out\":true")
    XCTAssertEqual(user.analyticsOptOut, true)
    XCTAssertFalse(user.sharesAnalytics)
  }

  func testFalse_shares() throws {
    XCTAssertTrue(try decode(extra: ",\"analytics_opt_out\":false").sharesAnalytics)
  }

  func testDatabaseRow_withAndWithoutColumn() throws {
    let base = """
    "id":"1","email":"a@b.co","email_verified_at":null,"full_name":null,"role":"player",
    "created_at":"2026-01-01T00:00:00Z","updated_at":"2026-01-01T00:00:00Z",
    "date_of_birth":null,"profile_photo_url":null
    """
    let old = try JSONDecoder().decode(SupabaseManager.DatabaseUser.self, from: Data("{\(base)}".utf8))
    XCTAssertNil(old.analyticsOptOut)
    XCTAssertNil(old.toUser().analyticsOptOut)
    let new = try JSONDecoder().decode(
      SupabaseManager.DatabaseUser.self, from: Data("{\(base),\"analytics_opt_out\":true}".utf8))
    XCTAssertEqual(new.analyticsOptOut, true)
    XCTAssertEqual(new.toUser().analyticsOptOut, true, "the mapper must carry the server setting onto User")
    XCTAssertFalse(new.toUser().sharesAnalytics)
  }
}
