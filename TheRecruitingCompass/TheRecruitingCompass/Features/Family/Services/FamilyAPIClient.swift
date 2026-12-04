import Auth
import Foundation
import OSLog
import Supabase

/// Calls the web API's family routes (server/api/family/**). Single place that owns auth, client
/// headers and mapping server errors to the message shown to the user — family features have no
/// Supabase edge functions to call.
struct FamilyAPIClient: Sendable {
  static let notConfiguredMessage = "App is not configured correctly. Please contact support."
  static let genericFailureMessage = "That didn't work. Check your connection and try again."

  let session: URLSession
  let baseURL: URL?
  let tokenProvider: @Sendable () async throws -> String
  /// Pause before the single automatic retry of a 409 `family_busy_retry` (a database deadlock that rolled back).
  var busyRetryDelay: Duration = .milliseconds(400)

  static func live(_ supabaseManager: SupabaseManager) -> FamilyAPIClient {
    FamilyAPIClient(
      session: .shared,
      baseURL: SupabaseConfig.apiBaseURL,
      tokenProvider: { try await supabaseManager.client.auth.session.accessToken }
    )
  }

  func regenerateCode(familyId: String) async throws -> RegenerateFamilyCodeResponse {
    let data = try await send("POST", "api/family/code/regenerate", body: ["familyId": familyId])
    return try JSONDecoder().decode(RegenerateFamilyCodeResponse.self, from: data)
  }

  func removeMember(memberId: String) async throws {
    _ = try await send("DELETE", "api/family/members/\(memberId)")
  }

  func fetchMembers(familyId: String) async throws -> FamilyMembersDetail {
    let data = try await send("GET", "api/family/members", query: [URLQueryItem(name: "familyId", value: familyId)])
    return try JSONDecoder().decode(FamilyMembersDetail.self, from: data)
  }

  /// POST /api/family/leave. `confirmDeleteFamily` is only sent once the user has confirmed the last-member
  /// delete warning the server asked for (409 `last_member_confirmation_required`).
  func leaveFamily(familyId: String, confirmDeleteFamily: Bool) async throws -> FamilyLeaveOutcome {
    struct Body: Encodable {
      let familyId: String
      let confirmDeleteFamily: Bool?
    }
    let body = Body(familyId: familyId, confirmDeleteFamily: confirmDeleteFamily ? true : nil)
    let data = try await send("POST", "api/family/leave", jsonBody: try JSONEncoder().encode(body))
    struct Result: Decodable { let outcome: FamilyLeaveOutcome? }
    return (try? JSONDecoder().decode(Result.self, from: data))?.outcome ?? .left
  }

  func joinFamily(familyCode: String) async throws -> JoinFamilyResponse? {
    let data = try await send("POST", "api/family/code/join", body: ["familyCode": familyCode])
    return try? JSONDecoder().decode(JoinFamilyResponse.self, from: data)
  }

  /// POST /api/family/player-details. `familyUnitId` is always sent explicitly: the server default (newest
  /// family joined) is only a convenience for old clients.
  func savePlayerDetails(familyId: String, details: PendingPlayerDetails) async throws {
    _ = try await send(
      "POST", "api/family/player-details",
      query: [URLQueryItem(name: "familyUnitId", value: familyId)],
      jsonBody: try JSONEncoder().encode(PlayerDetailsRequest(details))
    )
  }

  /// GET /api/family/pending-athlete: what a parent staged about an athlete who has not joined (first name and
  /// graduation year only). Parents of the family only; `familyUnitId` is sent so a multi-family parent reads
  /// the family on screen, not the newest one.
  func fetchPendingAthlete(familyId: String) async throws -> PendingAthlete? {
    let data = try await send(
      "GET", "api/family/pending-athlete", query: [URLQueryItem(name: "familyUnitId", value: familyId)]
    )
    return try JSONDecoder().decode(PendingAthleteResponse.self, from: data).pending
  }

  private func send(_ method: String, _ path: String, body: [String: String]? = nil) async throws -> Data {
    try await send(method, path, jsonBody: try body.map { try JSONEncoder().encode($0) })
  }

  private func send(
    _ method: String, _ path: String, query: [URLQueryItem] = [], jsonBody: Data? = nil
  ) async throws -> Data {
    do {
      return try await performSend(method, path, query: query, jsonBody: jsonBody)
    } catch FamilyError.busyRetry {
      // The server rolled the change back on a deadlock, so repeating it once is safe.
      try await Task.sleep(for: busyRetryDelay)
      return try await performSend(method, path, query: query, jsonBody: jsonBody)
    }
  }

  private func performSend(
    _ method: String, _ path: String, query: [URLQueryItem], jsonBody: Data?
  ) async throws -> Data {
    guard let baseURL else {
      familyServiceLogger.error("\(path, privacy: .public): API_BASE_URL is not configured")
      throw FamilyError.serverError(Self.notConfiguredMessage)
    }
    var url = baseURL.appendingPathComponent(path)
    if !query.isEmpty {
      // Never fall through without the query: a dropped familyUnitId would silently target the server default.
      guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
        throw FamilyError.noServerMessage
      }
      components.queryItems = query
      guard let withQuery = components.url else { throw FamilyError.noServerMessage }
      url = withQuery
    }
    var request = URLRequest(url: url)
    request.addClientHeaders()
    request.httpMethod = method
    request.setValue("Bearer \(try await tokenProvider())", forHTTPHeaderField: "Authorization")
    if let jsonBody {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = jsonBody
    }

    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await session.data(for: request)
    } catch {
      familyServiceLogger.error("\(method) \(path, privacy: .public) network error: \(error.localizedDescription)")
      throw FamilyError.serverError(error.localizedDescription)
    }
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
      let status = (response as? HTTPURLResponse)?.statusCode ?? -1
      familyServiceLogger.error("\(method) \(path, privacy: .public) failed: status=\(status)")
      throw Self.error(forFailure: data)
    }
    return data
  }

  /// Every failure keeps the server's own text; the machine-readable `data.code` only picks the case.
  static func error(forFailure data: Data) -> FamilyError {
    let message = serverMessage(in: data)
    switch errorCode(in: data) {
    case "last_member_confirmation_required": return .lastMemberConfirmationRequired(message ?? genericFailureMessage)
    case "family_busy_retry": return .busyRetry(message ?? genericFailureMessage)
    default: return message.map(FamilyError.serverError) ?? .noServerMessage
    }
  }

  private static func errorCode(in data: Data) -> String? {
    struct ErrorBody: Decodable {
      struct Payload: Decodable { let code: String? }
      let data: Payload?
    }
    return (try? JSONDecoder().decode(ErrorBody.self, from: data))?.data?.code
  }

  /// Nitro fills `statusMessage` with the HTTP reason phrase when a route sets none; that is not text to show.
  private static let genericReasonPhrases: Set<String> = [
    "bad request", "unauthorized", "forbidden", "not found", "conflict", "gone", "too many requests",
    "server error", "internal server error", "bad gateway", "service unavailable", "gateway timeout"
  ]

  /// h3 error bodies carry `message` (and `statusMessage`); anything else, or a bare HTTP reason phrase,
  /// is not safe to show.
  static func serverMessage(in data: Data) -> String? {
    struct ErrorBody: Decodable {
      let message: String?
      let statusMessage: String?
    }
    guard let body = try? JSONDecoder().decode(ErrorBody.self, from: data) else { return nil }
    return [body.message, body.statusMessage]
      .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
      .first { !$0.isEmpty && !genericReasonPhrases.contains($0.lowercased()) }
  }
}

/// Wire shape of POST /api/family/player-details (server/api/family/player-details.post.ts): one combined
/// `playerName`, camelCase keys, absent optionals omitted. Distinct from PendingPlayerDetails, whose
/// first_name/last_name shape is still what the invite route and the legacy direct write use.
private struct PlayerDetailsRequest: Encodable {
  let playerName: String
  let playerDob: String?
  let graduationYear: Int?
  let sport: String?
  let position: String?

  init(_ details: PendingPlayerDetails) {
    playerName = [details.firstName, details.lastName]
      .map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { !$0.isEmpty }
      .joined(separator: " ")
    playerDob = details.playerDob
    graduationYear = details.graduationYear
    sport = details.sport
    position = details.position
  }
}
