import Foundation
import OSLog
import Supabase

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "NuxProgressService")

protocol NuxProgressManaging: Sendable {
  func fetchNuxProgress(userId: String) async throws -> NuxProgress
  func saveNuxProgress(userId: String, progress: NuxProgress) async throws
}

/// The signed-in session a save would be sent under.
struct NuxSaveSession: Sendable {
  let accessToken: String
  let userId: UUID
}

/// Sendable: Stateless service with no mutable properties
final class NuxProgressServiceImpl: NuxProgressManaging, Sendable {
  private let supabaseManager: SupabaseManager
  private let apiBaseURL: @Sendable () -> URL?
  private let currentSession: @Sendable () async -> NuxSaveSession?
  private let send: @Sendable (URLRequest) async throws -> URLResponse

  /// The closures are seams for tests; production reads the real config, auth session and `URLSession`.
  init(
    supabaseManager: SupabaseManager,
    apiBaseURL: @escaping @Sendable () -> URL? = { SupabaseConfig.apiBaseURL },
    currentSession: (@Sendable () async -> NuxSaveSession?)? = nil,
    send: @escaping @Sendable (URLRequest) async throws -> URLResponse = { try await URLSession.shared.data(for: $0).1 }
  ) {
    self.supabaseManager = supabaseManager
    self.apiBaseURL = apiBaseURL
    self.currentSession = currentSession ?? { [supabaseManager] in
      guard let session = try? await supabaseManager.client.auth.session else { return nil }
      return NuxSaveSession(accessToken: session.accessToken, userId: session.user.id)
    }
    self.send = send
  }

  func fetchNuxProgress(userId: String) async throws -> NuxProgress {
    logger.debug("Fetching nux_progress for user: \(userId, privacy: .private)")

    struct NuxRow: Decodable {
      let nuxProgress: NuxProgress?

      enum CodingKeys: String, CodingKey {
        case nuxProgress = "nux_progress"
      }
    }

    let rows: [NuxRow] = try await supabaseManager.client
      .from("users")
      .select("nux_progress")
      .eq("id", value: userId)
      .limit(1)
      .execute()
      .value

    guard let row = rows.first, let progress = row.nuxProgress else {
      logger.debug("No nux_progress found for user \(userId, privacy: .private), returning empty")
      return .empty
    }

    logger.info("Fetched nux_progress for user \(userId, privacy: .private) (v\(progress.version))")
    return progress
  }

  func saveNuxProgress(userId: String, progress: NuxProgress) async throws {
    guard let baseURL = apiBaseURL() else {
      logger.warning("API_BASE_URL not configured, nux_progress not saved")
      throw NuxProgressAPIError.notConfigured
    }

    guard let session = await currentSession() else {
      logger.warning("No auth session, nux_progress not saved")
      throw NuxProgressAPIError.noSession
    }
    // The save carries whoever is signed in now; refuse when that is no longer the account that asked.
    guard NuxProgressAPIError.session(session.userId, belongsTo: userId) else {
      logger.warning("Signed-in account changed, nux_progress not saved")
      throw NuxProgressAPIError.accountChanged
    }

    let url = baseURL.appendingPathComponent("api/user/nux-progress")
    var request = URLRequest(url: url)
    request.addClientHeaders()
    request.httpMethod = "PATCH"
    request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")

    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    let payload = try encoder.encode(["nux_progress": progress])
    request.httpBody = payload

    let response = try await send(request)

    guard let http = response as? HTTPURLResponse else {
      logger.error("nux_progress save: invalid response")
      throw NuxProgressAPIError.invalidResponse
    }

    guard http.statusCode == 200 else {
      logger.error("nux_progress save failed: HTTP \(http.statusCode)")
      throw NuxProgressAPIError.serverError(http.statusCode)
    }

    logger.info("Saved nux_progress for user \(userId, privacy: .private)")
  }
}

enum NuxProgressAPIError: LocalizedError, Equatable {
  case invalidResponse
  case serverError(Int)
  case notConfigured
  case noSession
  case accountChanged

  static func session(_ sessionUserId: UUID, belongsTo userId: String) -> Bool {
    sessionUserId.uuidString.caseInsensitiveCompare(userId) == .orderedSame
  }

  var errorDescription: String? {
    switch self {
    case .invalidResponse: return "Couldn't reach the server."
    case .serverError(let code): return "Server error (\(code)). Please try again."
    case .notConfigured: return "API base URL is not configured."
    case .noSession: return "No signed-in session."
    case .accountChanged: return "The signed-in account changed before the save."
    }
  }
}
