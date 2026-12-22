import Auth
import Foundation
import Supabase

protocol DashboardVisitManaging: Sendable {
  /// Records that the signed-in user opened Home and returns the summary for `athleteId`'s family, or nil when there
  /// is nothing to show. `today` is the device's local day (`yyyy-MM-dd`).
  func recordVisit(athleteId: String, today: String) async throws -> AwaySummary?
  /// Hides the summary on every device until the next gap.
  func dismissSummary() async throws
}

enum DashboardVisitError: Error, Equatable {
  case notConfigured
  case server(Int)
  case invalidResponse
}

/// Mobile clients are CSRF-exempt app-wide, so these POSTs need no `x-csrf-token`.
final class DashboardVisitService: DashboardVisitManaging, Sendable {
  private let session: URLSession
  private let baseURLOverride: URL?
  private let tokenProvider: @Sendable () async throws -> String

  /// The token comes from the Supabase client, which renews it. `AuthManager.session` keeps the one from launch, which
  /// has expired by the time someone returns to an app left open for days.
  init(
    session: URLSession = .shared,
    baseURLOverride: URL? = nil,
    tokenProvider: @escaping @Sendable () async throws -> String = {
      try await SupabaseManager.shared.client.auth.session.accessToken
    }
  ) {
    self.session = session
    self.baseURLOverride = baseURLOverride
    self.tokenProvider = tokenProvider
  }

  private struct VisitBody: Encodable {
    let athleteId: String
    let today: String
  }

  private struct VisitResponse: Decodable {
    let summary: AwaySummary?
  }

  func recordVisit(athleteId: String, today: String) async throws -> AwaySummary? {
    let body = try JSONEncoder().encode(VisitBody(athleteId: athleteId, today: today))
    let data = try await post("api/dashboard/visit", body: body)
    return try JSONDecoder().decode(VisitResponse.self, from: data).summary
  }

  func dismissSummary() async throws {
    _ = try await post("api/dashboard/visit/dismiss", body: nil)
  }

  private func post(_ path: String, body: Data?) async throws -> Data {
    guard let baseURL = baseURLOverride ?? SupabaseConfig.apiBaseURL else {
      throw DashboardVisitError.notConfigured
    }
    var request = URLRequest(url: baseURL.appendingPathComponent(path))
    request.addClientHeaders()
    request.httpMethod = "POST"
    request.setValue("Bearer \(try await tokenProvider())", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    if let body {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = body
    }
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw DashboardVisitError.invalidResponse }
    guard http.statusCode == 200 else { throw DashboardVisitError.server(http.statusCode) }
    return data
  }
}
