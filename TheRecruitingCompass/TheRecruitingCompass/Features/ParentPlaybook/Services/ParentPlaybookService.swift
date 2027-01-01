import Auth
import Foundation
import Supabase

/// The web API's `/api/parent-playbook` routes.
protocol ParentPlaybookManaging: Sendable {
  /// The tip for `athleteId`'s Home, or nil. `today` is the parent's local day (`yyyy-MM-dd`).
  func tip(athleteId: String, today: String) async throws -> ParentTip?
  /// Hides a tip on every device.
  func dismiss(tipId: String) async throws
  func tipsOn() async throws -> Bool
  func setTipsOn(_ tipsOn: Bool) async throws
  /// Every tip, in the order the Playbook lists them.
  func allTips() async throws -> [ParentTip]
}

/// What the Playbook's view models talk to. Gallery screens swap in fixed answers, as with `Analytics.transport`.
enum ParentPlaybookServices {
  nonisolated(unsafe) static var current: any ParentPlaybookManaging = ParentPlaybookService()
}

enum ParentPlaybookError: Error, Equatable {
  case notConfigured
  case server(Int)
  case invalidResponse
}

/// Errors carry a status only, and nothing here logs: a tip's id or text must not reach logs or crash reports.
/// Mobile clients are CSRF-exempt app-wide, so the writes need no `x-csrf-token`.
struct ParentPlaybookService: ParentPlaybookManaging {
  private let session: URLSession
  private let baseURLOverride: URL?
  private let tokenProvider: @Sendable () async throws -> String

  /// The token comes from the Supabase client, which renews it.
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

  private struct TipBody: Encodable {
    let athleteId: String
    let today: String
  }

  private struct TipResponse: Decodable { let tip: ParentTip? }
  private struct DismissBody: Encodable { let tipId: String }
  private struct Settings: Codable { let tipsOn: Bool }
  private struct TipsResponse: Decodable { let tips: [ParentTip] }

  func tip(athleteId: String, today: String) async throws -> ParentTip? {
    let data = try await send("POST", "tip", body: TipBody(athleteId: athleteId, today: today))
    return try JSONDecoder().decode(TipResponse.self, from: data).tip
  }

  func dismiss(tipId: String) async throws {
    _ = try await send("POST", "dismiss", body: DismissBody(tipId: tipId))
  }

  func tipsOn() async throws -> Bool {
    try JSONDecoder().decode(Settings.self, from: try await send("GET", "settings")).tipsOn
  }

  func setTipsOn(_ tipsOn: Bool) async throws {
    _ = try await send("PATCH", "settings", body: Settings(tipsOn: tipsOn))
  }

  func allTips() async throws -> [ParentTip] {
    try JSONDecoder().decode(TipsResponse.self, from: try await send("GET", "tips")).tips
  }

  private func send(_ method: String, _ route: String, body: (some Encodable)? = String?.none) async throws -> Data {
    guard let baseURL = baseURLOverride ?? SupabaseConfig.apiBaseURL else { throw ParentPlaybookError.notConfigured }
    var request = URLRequest(url: baseURL.appendingPathComponent("api/parent-playbook/\(route)"))
    request.addClientHeaders()
    request.httpMethod = method
    request.setValue("Bearer \(try await tokenProvider())", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    if let body {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = try JSONEncoder().encode(body)
    }
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw ParentPlaybookError.invalidResponse }
    guard http.statusCode == 200 else { throw ParentPlaybookError.server(http.statusCode) }
    return data
  }
}
