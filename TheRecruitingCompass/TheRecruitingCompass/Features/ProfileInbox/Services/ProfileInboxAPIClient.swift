import Auth
import Foundation
import OSLog
import Supabase

private let inboxLogger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "ProfileInbox")

/// Calls `GET /api/player/profile/contacts` and `POST /api/player/profile/contacts/{id}/resolve`. Always sends
/// `familyUnitId`: a multi-family parent's request without it is a 400 and a guessed one could read another family.
struct ProfileInboxAPIClient: ProfileInboxServicing {
  let session: URLSession
  let baseURL: URL?
  let tokenProvider: @Sendable () async throws -> String

  static func live(_ supabaseManager: SupabaseManager = .shared) -> ProfileInboxAPIClient {
    ProfileInboxAPIClient(
      session: .shared,
      baseURL: SupabaseConfig.apiBaseURL,
      tokenProvider: { try await supabaseManager.client.auth.session.accessToken }
    )
  }

  func fetchInbox(familyUnitId: String) async throws -> ProfileInbox {
    let data = try await send(
      "GET", "api/player/profile/contacts", familyUnitId: familyUnitId, body: nil)
    return try JSONDecoder().decode(ProfileInbox.self, from: data)
  }

  func dismiss(leadId: String, familyUnitId: String) async throws {
    _ = try await send(
      "POST", "api/player/profile/contacts/\(leadId)/resolve", familyUnitId: familyUnitId,
      body: ["status": "dismissed"])
  }

  func resolve(leadId: String, interactionId: String, familyUnitId: String) async throws {
    _ = try await send(
      "POST", "api/player/profile/contacts/\(leadId)/resolve", familyUnitId: familyUnitId,
      body: ["status": "resolved", "interactionId": interactionId])
  }

  private func send(_ method: String, _ path: String, familyUnitId: String, body: [String: String]?) async throws -> Data {
    guard let baseURL else {
      inboxLogger.error("\(path, privacy: .public): API_BASE_URL is not configured")
      throw ProfileInboxError(message: nil)
    }
    guard var components = URLComponents(
      url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)
    else { throw ProfileInboxError(message: nil) }
    components.queryItems = [URLQueryItem(name: "familyUnitId", value: familyUnitId)]
    guard let url = components.url else { throw ProfileInboxError(message: nil) }

    var request = URLRequest(url: url)
    request.addClientHeaders()
    request.httpMethod = method
    request.setValue("Bearer \(try await tokenProvider())", forHTTPHeaderField: "Authorization")
    if let body {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = try JSONEncoder().encode(body)
    }

    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
      let status = (response as? HTTPURLResponse)?.statusCode ?? -1
      inboxLogger.error("\(method) \(path, privacy: .public) failed: status=\(status)")
      // Only the subscription gate has copy worth showing; other server text is a developer message.
      throw ProfileInboxError(message: status == 402 ? ServerErrorMessage.text(in: data) : nil)
    }
    return data
  }
}
