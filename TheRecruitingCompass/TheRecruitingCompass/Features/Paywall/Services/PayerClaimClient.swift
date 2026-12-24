import Foundation
import Supabase

enum PayerClaimError: Error, Equatable {
  case notConfigured
  case unauthenticated
  /// The session is not the account this claim was started for.
  case accountChanged
  /// The server answered and refused (a 4xx): sending the same claim again cannot succeed.
  case rejected(Int)
  /// A 5xx, a throttle or no answer at all: the claim may well succeed later.
  case transient

  var isRetryable: Bool { self == .transient }
}

protocol PayerClaimSending: Sendable {
  func claim(originalTransactionId: String, userId: String) async throws
}

/// `POST /api/billing/claim` (web#1936): the signed-in payer vouches for an App Store transaction they bought, which
/// is the only proof the webhook accepts before it binds a subscription to them.
struct PayerClaimClient: PayerClaimSending {
  private static let path = "api/billing/claim"

  private let session: URLSession
  private let baseURLOverride: URL?
  private let accessTokenProvider: @Sendable () async -> AccountToken?

  init(
    session: URLSession = .shared,
    baseURLOverride: URL? = nil,
    accessTokenProvider: @escaping @Sendable () async -> AccountToken? = {
      try? await AccountToken.current(in: .shared)
    }
  ) {
    self.session = session
    self.baseURLOverride = baseURLOverride
    self.accessTokenProvider = accessTokenProvider
  }

  func claim(originalTransactionId: String, userId: String) async throws {
    guard let baseURL = baseURLOverride ?? SupabaseConfig.apiBaseURL else { throw PayerClaimError.notConfigured }
    guard let account = await accessTokenProvider(), !account.accessToken.isEmpty else {
      throw PayerClaimError.unauthenticated
    }
    // Checked on every attempt: a claim belongs to the account that started it.
    guard account.userId.lowercased() == userId.lowercased() else { throw PayerClaimError.accountChanged }
    let token = account.accessToken

    var request = URLRequest(url: baseURL.appendingPathComponent(Self.path))
    request.addClientHeaders()
    request.httpMethod = "POST"
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONEncoder().encode(["originalTransactionId": originalTransactionId])

    let response: URLResponse
    do {
      (_, response) = try await session.data(for: request)
    } catch {
      throw PayerClaimError.transient
    }
    guard let http = response as? HTTPURLResponse else { throw PayerClaimError.transient }
    switch http.statusCode {
    case 200...299: return
    case 401: throw PayerClaimError.unauthenticated
    case 429, 500...599: throw PayerClaimError.transient
    default: throw PayerClaimError.rejected(http.statusCode)
    }
  }
}
