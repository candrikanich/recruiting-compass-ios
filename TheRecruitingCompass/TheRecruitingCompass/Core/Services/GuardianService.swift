import Foundation
import OSLog

enum GuardianServiceError: LocalizedError {
  case notConfigured
  case server(Int, message: String?)

  var errorDescription: String? {
    switch self {
    case .notConfigured:
      return "Couldn't reach the server. Check your connection and try again."
    case .server(_, let message):
      return message ?? "That didn't work. Check your connection and try again."
    }
  }

  /// The server's own sentence when it sent one (reason phrases are already filtered out), so a designed 429
  /// such as resend's `RATE_LIMITED` shows as written. A 429 with no usable text gets the shared rate-limit
  /// sentence; anything else gets the sentence naming the caller's action.
  func message(fallback: String) -> String {
    switch self {
    case .server(_, let message?):
      return message
    case .server(429, _):
      return AuthError.tooManyAttempts(retryAfter: nil).errorDescription ?? fallback
    default:
      return fallback
    }
  }
}

/// Request body for `POST /api/auth/signup-minor`.
private struct SignupMinorBody: Encodable {
  let email: String
  let password: String
  let firstName: String
  let lastName: String
  let dateOfBirth: String
  let guardianEmail: String?
  let captchaToken: String?
  // Onboarding step 1 (mirrors pages/signup.vue's pending_* draft) — optional,
  // carried through so a minor who fills these in isn't silently re-asked.
  let graduationYear: Int?
  let primarySport: String?
  let gender: String?
  let zipCode: String?
}

private struct AcceptClaimBody: Encodable {
  let consentAccepted: Bool
}

private struct ConfirmAthleteBody: Encodable {
  let playerId: String
  let consentAccepted: Bool
}

private struct ResendBody: Encodable {
  let guardianEmail: String?
}

protocol GuardianManaging: Sendable {
  /// Standalone signup for a 13-17 player who names a guardian. No session
  /// is returned — email confirmation is required exactly like the ordinary
  /// signup path.
  func signupMinor(
    email: String, password: String, firstName: String, lastName: String,
    dateOfBirth: String, guardianEmail: String?, captchaToken: String?,
    graduationYear: Int?, primarySport: String?, gender: String?, zipCode: String?
  ) async throws -> SignupMinorResult

  /// Guardian-confirmation status for the signed-in player.
  func fetchStatus(accessToken: String) async throws -> GuardianStatus

  /// Resends the guardian confirmation email, optionally to a new address.
  func resend(accessToken: String, guardianEmail: String?) async throws

  /// Resolves a claim token for the guardian's confirmation page. Public —
  /// the guardian may not have an account yet.
  func resolveClaim(token: String) async throws -> GuardianClaimDetails

  /// Confirms a claim. Requires the guardian to be signed in with the
  /// matching email — enforced server-side. `consentAccepted` is the consent box as it stands.
  func acceptClaim(token: String, accessToken: String, consentAccepted: Bool) async throws -> GuardianClaimAcceptResult

  /// The athletes the signed-in parent can confirm.
  func fetchPendingConfirmations(accessToken: String) async throws -> PendingConfirmations

  /// Confirms an athlete already in the parent's family. Throws `GuardianConfirmRefusal` for the refusals it names.
  func confirmAthlete(accessToken: String, playerId: String, consentAccepted: Bool) async throws
}

/// REST client for the guardian-linked-signup feature, hitting this app's
/// shared backend (`/server/api/**`) — the same host and CSRF/Bearer pattern
/// as `AthleteMessagesServiceImpl`/`PublicProfileServiceImpl`.
struct GuardianServiceImpl: GuardianManaging {
  private let session: URLSession
  private let baseURLOverride: URL?
  private let logger = Logger(subsystem: "com.recruitingcompass", category: "GuardianService")

  init(session: URLSession = .shared, baseURLOverride: URL? = nil) {
    self.session = session
    self.baseURLOverride = baseURLOverride
  }

  private var baseURL: URL? { baseURLOverride ?? SupabaseConfig.apiBaseURL }

  func signupMinor(
    email: String, password: String, firstName: String, lastName: String,
    dateOfBirth: String, guardianEmail: String?, captchaToken: String?,
    graduationYear: Int?, primarySport: String?, gender: String?, zipCode: String?
  ) async throws -> SignupMinorResult {
    let body = SignupMinorBody(
      email: email, password: password, firstName: firstName, lastName: lastName,
      dateOfBirth: dateOfBirth, guardianEmail: guardianEmail, captchaToken: captchaToken,
      graduationYear: graduationYear, primarySport: primarySport, gender: gender, zipCode: zipCode)
    let data = try await request("api/auth/signup-minor", method: "POST", body: body, accessToken: nil)
    return try JSONDecoder().decode(SignupMinorResult.self, from: data)
  }

  func fetchStatus(accessToken: String) async throws -> GuardianStatus {
    let data = try await request("api/guardian/status", method: "GET", body: Optional<Int>.none, accessToken: accessToken)
    return try JSONDecoder().decode(GuardianStatus.self, from: data)
  }

  func resend(accessToken: String, guardianEmail: String?) async throws {
    let body = ResendBody(guardianEmail: guardianEmail)
    _ = try await request("api/guardian/resend", method: "POST", body: body, accessToken: accessToken)
  }

  func resolveClaim(token: String) async throws -> GuardianClaimDetails {
    let escaped = token.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? token
    let data = try await request("api/guardian/claim/\(escaped)", method: "GET", body: Optional<Int>.none, accessToken: nil)
    return try JSONDecoder().decode(GuardianClaimDetails.self, from: data)
  }

  func acceptClaim(token: String, accessToken: String, consentAccepted: Bool) async throws -> GuardianClaimAcceptResult {
    let escaped = token.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? token
    let data = try await request(
      "api/guardian/claim/\(escaped)/accept", method: "POST",
      body: AcceptClaimBody(consentAccepted: consentAccepted), accessToken: accessToken)
    return try JSONDecoder().decode(GuardianClaimAcceptResult.self, from: data)
  }

  func fetchPendingConfirmations(accessToken: String) async throws -> PendingConfirmations {
    let data = try await request("api/guardian/confirm", method: "GET", body: Optional<Int>.none, accessToken: accessToken)
    return try JSONDecoder().decode(PendingConfirmations.self, from: data)
  }

  func confirmAthlete(accessToken: String, playerId: String, consentAccepted: Bool) async throws {
    _ = try await request(
      "api/guardian/confirm", method: "POST",
      body: ConfirmAthleteBody(playerId: playerId, consentAccepted: consentAccepted), accessToken: accessToken,
      refusal: Self.confirmRefusal)
  }

  private static func confirmRefusal(in data: Data) -> Error? {
    struct ErrorBody: Decodable {
      struct Payload: Decodable { let code: String? }
      let data: Payload?
    }
    let code = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.data?.code
    return code.flatMap(GuardianConfirmRefusal.init(rawValue:))
  }

  // MARK: - Networking

  private func request<B: Encodable>(
    _ path: String, method: String, body: B?, accessToken: String?, refusal: (Data) -> Error? = { _ in nil }
  ) async throws -> Data {
    guard let baseURL else { throw GuardianServiceError.notConfigured }
    var request = URLRequest(url: baseURL.appendingPathComponent(path))
    request.addClientHeaders()
    request.httpMethod = method
    if let accessToken {
      request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
    }
    if method != "GET" {
      let csrf = try await fetchCSRFToken(baseURL: baseURL)
      request.setValue(csrf, forHTTPHeaderField: "x-csrf-token")
    }
    if let body {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = try JSONEncoder().encode(body)
    }
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else {
      throw GuardianServiceError.server(-1, message: nil)
    }
    guard (200...299).contains(http.statusCode) else {
      throw refusal(data) ?? GuardianServiceError.server(http.statusCode, message: ServerErrorMessage.text(in: data))
    }
    return data
  }

  /// Port of `AthleteMessagesServiceImpl.fetchCSRFToken` (GET /api/csrf-token → cookie).
  private func fetchCSRFToken(baseURL: URL) async throws -> String {
    var request = URLRequest(url: baseURL.appendingPathComponent("api/csrf-token"))
    request.addClientHeaders()
    request.httpMethod = "GET"
    let (_, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
      throw GuardianServiceError.server(-1, message: nil)
    }
    let apiURL = baseURL.appendingPathComponent("api")
    guard let cookies = HTTPCookieStorage.shared.cookies(for: apiURL),
          let csrf = cookies.first(where: { $0.name == "csrf-token" }) else {
      throw GuardianServiceError.server(-1, message: nil)
    }
    return csrf.value
  }
}
