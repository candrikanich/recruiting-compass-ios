import Supabase
import XCTest
@testable import TheRecruitingCompass

/// ios#1053: saving on iOS keeps the stored player fields this app doesn't model.
/// Runs the real `PreferenceServiceImpl` against an in-memory `user_preferences` table.
@MainActor
final class PlayerDetailsUnknownFieldsTests: XCTestCase {
  nonisolated deinit {}

  private static let signedInId = "11111111-1111-1111-1111-111111111111"
  private static let athleteId = "22222222-2222-2222-2222-222222222222"
  private static let saveError = "Failed to save the athlete profile. Please try again."

  private var backend: PreferenceBackend!

  override func setUp() async throws {
    try await super.setUp()
    backend = PreferenceBackend(signedInId: Self.signedInId)
  }

  override func tearDown() {
    StubURLProtocol.handler = nil
    backend = nil
    super.tearDown()
  }

  // MARK: - Player details screen

  func test_playerDetails_savingKeepsUnmodeledFields() async {
    seed(Self.athleteId)
    let sut = makePlayerDetails(service: makeService())
    await sut.loadDetails()

    sut.details.gpa = 3.9
    await sut.saveDetails()

    let row = backend.row(Self.athleteId, "player")
    XCTAssertEqual(row["gpa"] as? Double, 3.9)
    assertUnmodeledFieldsKept(row)
    XCTAssertEqual(backend.writes, ["\(Self.athleteId)/player"], "only the athlete's row is written")
  }

  func test_playerDetails_clearingAFieldStillClearsIt() async {
    seed(Self.athleteId)
    let sut = makePlayerDetails(service: makeService())
    await sut.loadDetails()

    sut.details.clubTeam = nil
    await sut.saveDetails()

    let row = backend.row(Self.athleteId, "player")
    XCTAssertNil(row["club_team"])
    assertUnmodeledFieldsKept(row)
  }

  func test_playerDetails_differentHighSchoolDropsTheOldZipAndId() async {
    seed(Self.athleteId)
    let sut = makePlayerDetails(service: makeService())
    await sut.loadDetails()

    sut.details.highSchool = "Lakeside High"
    await sut.saveDetails()

    let row = backend.row(Self.athleteId, "player")
    XCTAssertEqual(row["high_school"] as? String, "Lakeside High")
    XCTAssertNil(row["school_zip"])
    XCTAssertNil(row["nces_school_id"])
    XCTAssertEqual(row["jersey_number"] as? Int, 12)
  }

  func test_playerDetails_clearingTheHighSchoolDropsItsZipAndId() async {
    seed(Self.athleteId)
    let sut = makePlayerDetails(service: makeService())
    await sut.loadDetails()

    sut.details.highSchool = nil
    await sut.saveDetails()

    let row = backend.row(Self.athleteId, "player")
    XCTAssertNil(row["high_school"])
    XCTAssertNil(row["school_zip"])
    XCTAssertNil(row["nces_school_id"])
  }

  func test_playerDetails_sameHighSchoolRetypedKeepsItsZipAndId() async {
    seed(Self.athleteId)
    let sut = makePlayerDetails(service: makeService())
    await sut.loadDetails()

    sut.details.highSchool = " riverbend HIGH "
    await sut.saveDetails()

    assertUnmodeledFieldsKept(backend.row(Self.athleteId, "player"))
  }

  func test_playerDetails_firstHighSchoolKeepsAnAlreadyStoredZip() async {
    backend.seed(Self.athleteId, "player", ["school_zip": "00000"])
    let sut = makePlayerDetails(service: makeService())
    await sut.loadDetails()

    sut.details.highSchool = "Lakeside High"
    await sut.saveDetails()

    XCTAssertEqual(backend.row(Self.athleteId, "player")["school_zip"] as? String, "00000")
  }

  func test_playerDetails_withNothingStored_insertsWhatWasTyped() async {
    let sut = makePlayerDetails(service: makeService())
    await sut.loadDetails()

    sut.details.gpa = 3.1
    await sut.saveDetails()

    XCTAssertEqual(backend.row(Self.athleteId, "player")["gpa"] as? Double, 3.1)
  }

  func test_playerDetails_afterAFailedLoad_doesNotSaveAndKeepsTheTypedText() async {
    seed(Self.athleteId)
    backend.failingReads = ["player"]
    let sut = makePlayerDetails(service: makeService())
    await sut.loadDetails()
    sut.errorMessage = nil

    sut.details.clubTeam = "Typed Club"
    await sut.saveDetails()

    XCTAssertEqual(backend.writes, [])
    XCTAssertEqual(sut.errorMessage, Self.saveError)
    XCTAssertEqual(sut.details.clubTeam, "Typed Club")
    XCTAssertEqual(sut.saveStatus, .idle)
  }

  /// An edit marks the screen as saving before the auto-save runs, which locks the sheet until the status resets.
  func test_playerDetails_autoSaveAfterAFailedLoad_stopsShowingSaving() async throws {
    seed(Self.athleteId)
    backend.failingReads = ["player"]
    let sut = makePlayerDetails(service: makeService())
    await sut.loadDetails()
    sut.errorMessage = nil

    sut.updateGPA(3.0)
    XCTAssertEqual(sut.saveStatus, .saving)
    let deadline = Date().addingTimeInterval(10)
    while sut.errorMessage == nil, Date() < deadline {
      try await Task.sleep(for: .milliseconds(20))
    }

    XCTAssertEqual(sut.errorMessage, Self.saveError)
    XCTAssertEqual(sut.saveStatus, .idle)
    XCTAssertEqual(backend.writes, [])
  }

  func test_playerDetails_savesAgainOnceALaterLoadSucceeds() async {
    seed(Self.athleteId)
    backend.failingReads = ["player"]
    let sut = makePlayerDetails(service: makeService())
    await sut.loadDetails()
    await sut.loadDetails()

    await sut.saveDetails()

    XCTAssertEqual(backend.writes, ["\(Self.athleteId)/player"])
  }

  func test_save_whenTheCurrentRecordCannotBeRead_writesNothing() async {
    seed(Self.athleteId)
    backend.failingReads = ["player"]

    do {
      _ = try await makeService().savePreferences(category: .player, userId: Self.athleteId, data: PlayerDetails())
      XCTFail("expected the save to fail")
    } catch {
      XCTAssertEqual(backend.writes, [])
    }
  }

  func test_save_ofAnotherCategory_carriesNothingOver() async throws {
    backend.seed(Self.athleteId, "location", ["zip": "00000", "extra": "old"])
    var location = HomeLocation.default
    location.zip = "11111"

    _ = try await makeService().savePreferences(category: .location, userId: Self.athleteId, data: location)

    XCTAssertNil(backend.row(Self.athleteId, "location")["extra"])
  }

  // MARK: - Onboarding

  func test_onboarding_step1KeepsUnmodeledFields() async throws {
    seed(Self.signedInId)
    let sut = try await makeOnboarding()

    let saved = await sut.saveStep1()

    XCTAssertTrue(saved)
    let row = backend.row(Self.signedInId, "player")
    XCTAssertEqual(row["graduation_year"] as? Int, 2030)
    assertUnmodeledFieldsKept(row)
  }

  func test_onboarding_whenTheProfileCannotBeRead_writesNothing() async throws {
    seed(Self.signedInId)
    backend.failingReads = ["player"]
    let sut = try await makeOnboarding()

    let saved = await sut.saveStep1()

    XCTAssertFalse(saved)
    XCTAssertEqual(backend.writes, [])
    XCTAssertNotNil(sut.errorMessage)
    XCTAssertEqual(sut.zipCode, "22222")
  }

  func test_onboarding_whenTheLocationCannotBeRead_doesNotOverwriteIt() async throws {
    seed(Self.signedInId)
    backend.failingReads = ["location"]
    let sut = try await makeOnboarding()

    let saved = await sut.saveStep1()

    XCTAssertFalse(saved)
    XCTAssertFalse(backend.writes.contains("\(Self.signedInId)/location"))
    XCTAssertNotNil(sut.errorMessage)
  }

  // MARK: - Quick messages

  func test_quickMessage_savingTheMajorKeepsUnmodeledFields() async {
    seed(Self.athleteId)
    let sut = QuickCommunicationViewModel(
      coach: makeCoach(), schoolName: "Test University",
      templatesService: MockCommunicationTemplatesService(), preferenceService: makeService()
    )
    sut.configureContext(loggedBy: Self.signedInId, familyUnitId: "family-1", athleteUserId: Self.athleteId)
    sut.intendedMajorDraft = "Biology"

    await sut.saveIntendedMajor()

    let row = backend.row(Self.athleteId, "player")
    XCTAssertEqual(row["intended_major"] as? String, "Biology")
    assertUnmodeledFieldsKept(row)
    XCTAssertEqual(backend.writes, ["\(Self.athleteId)/player"])
  }

  // MARK: - Helpers

  private func seed(_ userId: String) {
    backend.seed(userId, "player", [
      "high_school": "Riverbend High", "club_team": "Sample Club", "gpa": 3.5,
      "school_zip": "00000", "nces_school_id": "000000000000", "jersey_number": 12,
      "future_field": ["flag": true, "list": [1, 2], "empty": NSNull()] as [String: Any]
    ])
  }

  private func assertUnmodeledFieldsKept(_ row: [String: Any], file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(row["school_zip"] as? String, "00000", file: file, line: line)
    XCTAssertEqual(row["nces_school_id"] as? String, "000000000000", file: file, line: line)
    XCTAssertEqual(row["jersey_number"] as? Int, 12, file: file, line: line)
    XCTAssertEqual(
      row["future_field"] as? NSDictionary,
      ["flag": true, "list": [1, 2], "empty": NSNull()] as NSDictionary, file: file, line: line)
  }

  private func makeClient() -> SupabaseClient {
    let backend = backend!
    StubURLProtocol.handler = { backend.respond(to: $0) }
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    return SupabaseClient(
      supabaseURL: URL(string: "https://fake.invalid")!,
      supabaseKey: "anon-key",
      options: SupabaseClientOptions(
        auth: .init(storage: MemoryAuthStorage(), autoRefreshToken: false),
        global: .init(session: URLSession(configuration: config))
      )
    )
  }

  private func makeService() -> PreferenceServiceImpl {
    PreferenceServiceImpl(supabaseManager: SupabaseManager(client: makeClient()))
  }

  private func makePlayerDetails(service: PreferenceServiceImpl) -> PlayerDetailsViewModel {
    PlayerDetailsViewModel(
      preferenceService: service, userRole: .parent, targetUserId: Self.athleteId,
      photoService: MockProfilePhotoService(), videoLinksService: MockVideoLinksService(),
      authManager: MockAuthManager()
    )
  }

  /// Onboarding saves the signed-in athlete's own row, so it needs a session.
  private func makeOnboarding() async throws -> OnboardingV2ViewModel {
    let client = makeClient()
    _ = try await client.auth.signIn(email: "athlete@example.com", password: "sample-password")
    let sut = OnboardingV2ViewModel(
      preferenceService: PreferenceServiceImpl(supabaseManager: SupabaseManager(client: client)),
      authManager: MockAuthManager()
    )
    sut.primarySport = "Baseball"
    sut.graduationYear = 2030
    sut.zipCode = "22222"
    return sut
  }

  private func makeCoach() -> Coach {
    Coach(
      id: "coach-1", firstName: "Sam", lastName: "Sample", email: "coach@example.com",
      phone: nil, position: "head", schoolId: "school-1", twitterHandle: nil, instagramHandle: nil, notes: nil,
      responsivenessScore: 0, lastContactDate: nil, nextContactDate: nil, followUpThresholdDays: nil,
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z"
    )
  }
}

/// Just enough of auth, `users` and `user_preferences` for the preference service.
private final class PreferenceBackend: @unchecked Sendable {
  /// Categories whose next read fails; the one after succeeds, as after a dropped connection.
  var failingReads: Set<String> = []
  private(set) var writes: [String] = []
  private var rows: [String: [String: Any]] = [:]
  private let signedInId: String

  init(signedInId: String) { self.signedInId = signedInId }

  func seed(_ userId: String, _ category: String, _ data: [String: Any]) { rows["\(userId)/\(category)"] = data }
  func row(_ userId: String, _ category: String) -> [String: Any] { rows["\(userId)/\(category)"] ?? [:] }

  func respond(to request: URLRequest) -> (HTTPURLResponse, Data) {
    let url = request.url!
    let timestamp = "2026-01-01T00:00:00Z"
    if url.path.hasSuffix("/token") {
      let expiresAt = Int(Date().timeIntervalSince1970) + 3600
      return reply(url, 200, [
        "access_token": "a.b.c", "token_type": "bearer", "expires_in": 3600, "expires_at": expiresAt,
        "refresh_token": "refresh",
        "user": [
          "id": signedInId, "email": "athlete@example.com", "aud": "authenticated",
          "app_metadata": [String: Any](), "user_metadata": [String: Any](),
          "created_at": timestamp, "updated_at": timestamp
        ] as [String: Any]
      ] as [String: Any])
    }
    if url.path.hasSuffix("/users") {
      return reply(url, 200, [
        "id": signedInId, "email": "athlete@example.com", "full_name": "Sample Athlete", "role": "player",
        "created_at": timestamp, "updated_at": timestamp
      ])
    }
    let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
    func filter(_ name: String) -> String? {
      items.first { $0.name == name }?.value.map { String($0.dropFirst("eq.".count)) }
    }
    if request.httpMethod == "GET" {
      let category = filter("category") ?? ""
      if failingReads.remove(category) != nil { return reply(url, 500, ["message": "unavailable"]) }
      let stored = rows["\(filter("user_id") ?? "")/\(category)"]
      return reply(url, 200, stored.map { [["data": $0]] } ?? [])
    }
    let body = Self.body(of: request)
    let key = "\(filter("user_id") ?? body["user_id"] as? String ?? "")/\(filter("category") ?? body["category"] as? String ?? "")"
    writes.append(key)
    rows[key] = body["data"] as? [String: Any]
    return reply(url, 200, [Any]())
  }

  private func reply(_ url: URL, _ status: Int, _ json: Any) -> (HTTPURLResponse, Data) {
    let response = HTTPURLResponse(
      url: url, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
    return (response, try! JSONSerialization.data(withJSONObject: json))
  }

  private static func body(of request: URLRequest) -> [String: Any] {
    var data = request.httpBody ?? Data()
    if data.isEmpty, let stream = request.httpBodyStream {
      stream.open()
      var buffer = [UInt8](repeating: 0, count: 4096)
      while stream.hasBytesAvailable {
        let count = stream.read(&buffer, maxLength: buffer.count)
        guard count > 0 else { break }
        data.append(buffer, count: count)
      }
      stream.close()
    }
    let json = try? JSONSerialization.jsonObject(with: data)
    return (json as? [String: Any]) ?? (json as? [[String: Any]])?.first ?? [:]
  }
}
