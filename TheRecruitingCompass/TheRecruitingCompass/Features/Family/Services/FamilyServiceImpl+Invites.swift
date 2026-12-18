import Foundation
import Supabase
import OSLog

// MARK: - Invite Methods

extension FamilyServiceImpl {
  // Surfaces the server's own text (see `ServerErrorMessage.text(in:)`) so the UI shows the real
  // reason (e.g. "already a member"). No usable message means `.noServerMessage`, so the calling view
  // model shows its own sentence instead of a status code or a bare "Server Error".
  static func serverFailure(from data: Data) -> FamilyError {
    ServerErrorMessage.text(in: data).map(FamilyError.serverError) ?? .noServerMessage
  }

  struct InviteRequestBody: Encodable {
    let email: String
    let role: String
    let pendingPlayerDetails: PendingPlayerDetails?
    let familyUnitId: String?

    enum CodingKeys: String, CodingKey {
      case email
      case role
      case pendingPlayerDetails = "pending_player_details"
      case familyUnitId = "family_unit_id"
    }
  }

  func sendEmailInvite(
    email: String,
    role: String,
    pendingPlayerDetails: PendingPlayerDetails? = nil,
    familyUnitId: String? = nil
  ) async throws {
    guard let baseURL = apiBaseURL else {
      familyServiceLogger.error("sendEmailInvite: API_BASE_URL not configured")
      throw FamilyError.serverError("API base URL not configured. Set API_BASE_URL for invite features.")
    }
    let inviteURL = baseURL.appendingPathComponent("api/family/invite")
    familyServiceLogger.info("sendEmailInvite: POST \(inviteURL.absoluteString, privacy: .public) email=\(email.prefix(3))*** role=\(role)")

    let token = try await apiAccessToken()

    var request = URLRequest(url: baseURL.appendingPathComponent("api/family/invite"))
    request.addClientHeaders()
    request.httpMethod = "POST"
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONEncoder().encode(
      InviteRequestBody(
        email: email, role: role, pendingPlayerDetails: pendingPlayerDetails, familyUnitId: familyUnitId
      )
    )

    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await apiSession.data(for: request)
    } catch {
      familyServiceLogger.error("sendEmailInvite network error: \(error.localizedDescription, privacy: .public)")
      throw FamilyError.noServerMessage
    }

    guard let http = response as? HTTPURLResponse else {
      familyServiceLogger.error("sendEmailInvite: response was not HTTPURLResponse")
      throw FamilyError.noServerMessage
    }

    guard (200..<300).contains(http.statusCode) else {
      let bodyString = String(data: data, encoding: .utf8) ?? "(unable to decode)"
      familyServiceLogger.error("sendEmailInvite failed: status=\(http.statusCode), body=\(bodyString, privacy: .private)")
      throw Self.serverFailure(from: data)
    }

    familyServiceLogger.info("sendEmailInvite success: status=\(http.statusCode)")
  }

  func fetchPendingInvitations() async throws -> [FamilyInvitation] {
    guard let baseURL = SupabaseConfig.apiBaseURL else {
      familyServiceLogger.debug("fetchPendingInvitations: API_BASE_URL not configured, returning empty")
      return []
    }
    familyServiceLogger.debug("Fetching pending invitations")
    let token = try await supabaseManager.client.auth.session.accessToken

    var request = URLRequest(url: baseURL.appendingPathComponent("api/family/invitations"))
    request.addClientHeaders()
    request.httpMethod = "GET"
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
      familyServiceLogger.warning("fetchPendingInvitations returned non-200, treating as empty")
      return []
    }

    struct InvitationsResponse: Codable {
      let invitations: [FamilyInvitation]
    }
    do {
      let decoded = try JSONDecoder().decode(InvitationsResponse.self, from: data)
      familyServiceLogger.info("Fetched \(decoded.invitations.count) pending invitations")
      return decoded.invitations
    } catch {
      let bodyPreview = String(data: data.prefix(500), encoding: .utf8) ?? "(unable to decode)"
      familyServiceLogger.error("fetchPendingInvitations decode failed: \(error.localizedDescription, privacy: .public), body=\(bodyPreview, privacy: .private)")
      throw error
    }
  }

  func fetchInvitationsAddressed(toEmail email: String) async throws -> [FamilyInvitation] {
    try await supabaseManager.client
      .from("family_invitations")
      .select("id, family_unit_id, invited_email, role, status, expires_at")
      .eq("status", value: FamilyInvitation.Status.pending.rawValue)
      .eq("invited_email", value: email.lowercased())
      .gt("expires_at", value: ISO8601DateFormatter().string(from: .now))
      .execute()
      .value
  }

  func revokeInvitation(id: String) async throws {
    familyServiceLogger.debug("Revoking invitation: \(id, privacy: .private)")
    guard let baseURL = apiBaseURL else {
      throw FamilyError.serverError("API base URL not configured")
    }
    let token = try await apiAccessToken()

    let safeId = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
    var request = URLRequest(
      url: baseURL
        .appendingPathComponent("api/family/invitations")
        .appendingPathComponent(safeId)
    )
    request.addClientHeaders()
    request.httpMethod = "DELETE"
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

    let (_, response) = try await apiSession.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
      familyServiceLogger.error("revokeInvitation failed for: \(id, privacy: .private)")
      throw FamilyError.serverError("Failed to revoke invite")
    }
    familyServiceLogger.info("Invitation revoked: \(id, privacy: .private)")
  }

  func lookupInviteByToken(_ token: String) async throws -> InviteDetails {
    familyServiceLogger.debug("Looking up invite by token")
    guard let baseURL = SupabaseConfig.apiBaseURL else {
      throw FamilyError.serverError("API base URL not configured")
    }

    let safeToken = token.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? token
    let url = baseURL
      .appendingPathComponent("api/family/invite")
      .appendingPathComponent(safeToken)
    var request = URLRequest(url: url)
    request.addClientHeaders()
    let (data, response) = try await URLSession.shared.data(for: request)

    guard let http = response as? HTTPURLResponse else {
      throw FamilyError.serverError("Invalid response")
    }
    switch http.statusCode {
    case 200:
      let details = try JSONDecoder().decode(InviteDetails.self, from: data)
      familyServiceLogger.info("Invite lookup succeeded: status=200")
      return details
    case 404:
      familyServiceLogger.info("Invite not found")
      throw InviteError.notFound
    case 409:
      familyServiceLogger.info("Invite already accepted")
      throw InviteError.alreadyAccepted
    case 410:
      familyServiceLogger.info("Invite expired")
      throw InviteError.expired
    default:
      familyServiceLogger.error("lookupInviteByToken unexpected status: \(http.statusCode)")
      throw FamilyError.serverError("Unexpected status \(http.statusCode)")
    }
  }

  @discardableResult
  func acceptInvite(token: String) async throws -> AcceptInviteResponse {
    familyServiceLogger.debug("Accepting invite")
    guard let baseURL = apiBaseURL else {
      throw FamilyError.serverError("API base URL not configured")
    }
    let accessToken = try await apiAccessToken()

    let safeToken = token.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? token
    var request = URLRequest(
      url: baseURL
        .appendingPathComponent("api/family/invite")
        .appendingPathComponent(safeToken)
        .appendingPathComponent("accept")
    )
    request.addClientHeaders()
    request.httpMethod = "POST"
    request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = Data("{}".utf8)

    let (data, response) = try await apiSession.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
      familyServiceLogger.error("acceptInvite failed: status=\((response as? HTTPURLResponse)?.statusCode ?? -1)")
      throw Self.serverFailure(from: data)
    }
    do {
      let decoded = try JSONDecoder().decode(AcceptInviteResponse.self, from: data)
      familyServiceLogger.info("Invite accepted: status=\(http.statusCode)")
      return decoded
    } catch {
      let bodyPreview = String(data: data.prefix(500), encoding: .utf8) ?? "(unable to decode)"
      familyServiceLogger.error("acceptInvite decode failed: \(error.localizedDescription, privacy: .public), body=\(bodyPreview, privacy: .private)")
      throw error
    }
  }

  // Decline does NOT require authentication (spec: public endpoint)
  func declineInvite(token: String) async throws {
    familyServiceLogger.debug("Declining invite")
    guard let baseURL = SupabaseConfig.apiBaseURL else {
      throw FamilyError.serverError("API base URL not configured")
    }

    let safeToken = token.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? token
    var request = URLRequest(
      url: baseURL
        .appendingPathComponent("api/family/invite")
        .appendingPathComponent(safeToken)
        .appendingPathComponent("decline")
    )
    request.addClientHeaders()
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = Data("{}".utf8)

    let (_, response) = try await apiSession.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
      familyServiceLogger.error("declineInvite failed: status=\((response as? HTTPURLResponse)?.statusCode ?? -1)")
      throw FamilyError.serverError("Failed to decline invite")
    }
    familyServiceLogger.info("Invite declined: status=\(http.statusCode)")
  }

  // One server-side call that creates and emails the replacement before revoking the old invitation
  // (web#2298). The client must never revoke first: a failed send would leave the invitee with no link.
  func resendInvitation(id: String) async throws {
    familyServiceLogger.debug("Resending invitation: \(id, privacy: .private)")
    guard let baseURL = apiBaseURL else {
      throw FamilyError.serverError("API base URL not configured")
    }
    let token = try await apiAccessToken()

    let safeId = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
    var request = URLRequest(
      url: baseURL
        .appendingPathComponent("api/family/invitations")
        .appendingPathComponent(safeId)
        .appendingPathComponent("resend")
    )
    request.addClientHeaders()
    request.httpMethod = "POST"
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await apiSession.data(for: request)
    } catch {
      familyServiceLogger.error("resendInvitation network error: \(error.localizedDescription, privacy: .public)")
      throw FamilyError.noServerMessage
    }
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
      familyServiceLogger.error("resendInvitation failed: status=\((response as? HTTPURLResponse)?.statusCode ?? -1)")
      // The route's own rate limit (shared 10/h invite bucket) answers with the bare phrase
      // `ServerErrorMessage` filters out for middleware 429s; web's toast shows it for this action, so we do too.
      if (response as? HTTPURLResponse)?.statusCode == 429 {
        throw FamilyError.serverError("Too many requests")
      }
      throw Self.serverFailure(from: data)
    }
    familyServiceLogger.info("Invitation resent: status=\(http.statusCode)")
  }
}
