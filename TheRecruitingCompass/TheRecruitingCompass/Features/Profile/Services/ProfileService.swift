import Foundation
import Supabase
import OSLog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "ProfileService")

// MARK: - Errors

enum ProfileServiceError: LocalizedError {
    case notConfigured
    case wrongPassword
    case sessionExpired
    case tooManyAttempts
    case serverError(String)
    case networkError(Error)
    case noPendingDeletion
    case exportRateLimited
    /// The server's own text for a rejected date of birth (400 fieldErrors / 403 date_of_birth_locked_for_minor).
    case dateOfBirth(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Service is not available."
        case .wrongPassword:
            return "Current password is incorrect."
        case .sessionExpired:
            return "Your session has expired. Please sign in again."
        case .tooManyAttempts:
            return "Too many attempts. Try again later."
        case .serverError(let message):
            return message
        case .networkError:
            return "Network error. Please check your connection."
        case .noPendingDeletion:
            return "No pending deletion to cancel."
        case .dateOfBirth(let message):
            return message
        case .exportRateLimited:
            return "You can only export your data once per day. Please try again tomorrow."
        }
    }
}

// MARK: - Protocol

protocol ProfileManaging: Sendable {
    func updatePersonalInfo(fullName: String, dateOfBirth: String?) async throws
    func changeEmail(newEmail: String, currentPassword: String) async throws
    func changePassword(currentPassword: String, newPassword: String) async throws
    func getDeletionStatus() async throws -> Date?
    func requestDeletion() async throws
    func cancelDeletion() async throws
    func requestDataExport() async throws -> URL
}

/// The server deletes an account 30 days after it's asked to. Until then the request can be canceled.
enum AccountDeletion {
    static func date(requestedAt: Date) -> Date {
        Calendar.current.date(byAdding: .day, value: 30, to: requestedAt) ?? requestedAt
    }
}

// MARK: - Implementation

final class ProfileServiceImpl: ProfileManaging, Sendable {
    private let supabaseManager: SupabaseManager
    private let session: URLSession
    private let baseURLOverride: URL?
    private let tokenProviderOverride: (@Sendable () async throws -> String)?

    /// `session`, `baseURL` and `tokenProvider` exist so request/response wiring can be tested without the network.
    init(
        supabaseManager: SupabaseManager = .shared,
        session: URLSession = .shared,
        baseURL: URL? = nil,
        tokenProvider: (@Sendable () async throws -> String)? = nil
    ) {
        self.supabaseManager = supabaseManager
        self.session = session
        self.baseURLOverride = baseURL
        self.tokenProviderOverride = tokenProvider
    }

    func updatePersonalInfo(fullName: String, dateOfBirth: String?) async throws {
        struct Body: Encodable {
            let full_name: String
            let date_of_birth: String?
        }
        try await post(
            path: "api/user/profile",
            method: "PATCH",
            body: Body(full_name: fullName, date_of_birth: dateOfBirth)
        )
    }

    func changeEmail(newEmail: String, currentPassword: String) async throws {
        struct Body: Encodable {
            let newEmail: String
            let currentPassword: String
        }
        try await post(
            path: "api/auth/change-email",
            method: "POST",
            body: Body(newEmail: newEmail, currentPassword: currentPassword)
        )
    }

    func changePassword(currentPassword: String, newPassword: String) async throws {
        struct Body: Encodable {
            let currentPassword: String
            let newPassword: String
        }
        try await post(
            path: "api/auth/change-password",
            method: "POST",
            body: Body(currentPassword: currentPassword, newPassword: newPassword)
        )
    }

    /// Nil only when the server says nothing is pending. A failure throws, so it can't pass for a canceled request.
    func getDeletionStatus() async throws -> Date? {
        guard let baseURL = baseURLOverride ?? SupabaseConfig.apiBaseURL else {
            logger.error("apiBaseURL not configured")
            throw ProfileServiceError.notConfigured
        }
        let url = baseURL.appendingPathComponent("api/account/deletion-status")
        let token = try await accessToken()
        var request = URLRequest(url: url)
        request.addClientHeaders()
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            logger.error("getDeletionStatus network error: \(error.localizedDescription)")
            throw ProfileServiceError.networkError(error)
        }

        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            logger.error("getDeletionStatus server error")
            throw ProfileServiceError.serverError("Request failed. Please try again.")
        }

        struct StatusResponse: Decodable {
            let deletion_requested_at: String?
        }
        guard let raw = try JSONDecoder().decode(StatusResponse.self, from: data).deletion_requested_at else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = formatter.date(from: raw) ?? ISO8601DateFormatter().date(from: raw) else {
            throw ProfileServiceError.serverError("Invalid response.")
        }
        return date
    }

    func requestDeletion() async throws {
        struct EmptyBody: Encodable {}
        try await post(path: "api/account/request-deletion", method: "POST", body: EmptyBody())
    }

    func cancelDeletion() async throws {
        struct EmptyBody: Encodable {}
        try await post(path: "api/account/cancel-deletion", method: "POST", body: EmptyBody())
    }

    /// Web returns a signed ZIP link (7-day expiry) rather than the bytes. The archive is
    /// downloaded to a local file so the share sheet hands over the ZIP itself, not a link
    /// that expires.
    func requestDataExport() async throws -> URL {
        let downloadURL = try await requestExportLink()
        return try await downloadArchive(from: downloadURL)
    }

    private func requestExportLink() async throws -> URL {
        guard let baseURL = SupabaseConfig.apiBaseURL else {
            logger.error("apiBaseURL not configured")
            throw ProfileServiceError.notConfigured
        }
        let token = try await supabaseManager.client.auth.session.accessToken
        var request = URLRequest(url: baseURL.appendingPathComponent("api/user/export"))
        request.addClientHeaders()
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data("{}".utf8)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            logger.error("requestDataExport network error: \(error.localizedDescription)")
            throw ProfileServiceError.networkError(error)
        }

        guard let http = response as? HTTPURLResponse else {
            throw ProfileServiceError.serverError("Invalid response.")
        }
        if http.statusCode == 429 { throw Self.rateLimitError(from: data) }

        struct ExportResponse: Decodable {
            let downloadUrl: URL
        }
        guard (200..<300).contains(http.statusCode),
              let decoded = try? JSONDecoder().decode(ExportResponse.self, from: data) else {
            logger.error("requestDataExport failed (\(http.statusCode))")
            throw ProfileServiceError.serverError("Could not generate your data export. Please try again later.")
        }
        return decoded.downloadUrl
    }

    private func downloadArchive(from url: URL) async throws -> URL {
        let tempURL: URL
        let response: URLResponse
        do {
            (tempURL, response) = try await URLSession.shared.download(from: url)
        } catch {
            logger.error("requestDataExport download error: \(error.localizedDescription)")
            throw ProfileServiceError.networkError(error)
        }
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw ProfileServiceError.serverError("Could not download your data export. Please try again later.")
        }

        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("recruiting-compass-data-export.zip")
        do {
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: tempURL, to: destination)
        } catch {
            logger.error("requestDataExport file move error: \(error.localizedDescription)")
            throw ProfileServiceError.serverError("Could not save your data export. Please try again.")
        }
        return destination
    }

    /// The export endpoint's 429 carries `data.retryAfter` (one day); the global request
    /// limiter's 429 does not, and should not tell the user to wait until tomorrow.
    static func rateLimitError(from body: Data) -> ProfileServiceError {
        struct Body: Decodable {
            struct Payload: Decodable { let retryAfter: Int? }
            let data: Payload?
        }
        let retryAfter = (try? JSONDecoder().decode(Body.self, from: body))?.data?.retryAfter
        return (retryAfter ?? 0) >= 86_400
            ? .exportRateLimited
            : .serverError("Too many requests. Please wait a moment and try again.")
    }

    /// Only the server's `incorrect_password` code means the typed password was wrong; other 401s
    /// (invalid/expired token, account without an email) are about the session.
    static func isIncorrectPassword(body: Data) -> Bool {
        struct Body: Decodable {
            struct Payload: Decodable { let code: String? }
            let data: Payload?
        }
        return (try? JSONDecoder().decode(Body.self, from: body))?.data?.code == "incorrect_password"
    }

    /// Picks the server's date-of-birth message out of a failed PATCH /api/user/profile, if it carries one.
    static func dateOfBirthError(from body: Data) -> ProfileServiceError? {
        struct Body: Decodable {
            struct Payload: Decodable {
                struct Fields: Decodable { let date_of_birth: [String]? }
                let code: String?
                let fieldErrors: Fields?
            }
            let statusMessage: String?
            let message: String?
            let data: Payload?
        }
        guard let decoded = try? JSONDecoder().decode(Body.self, from: body) else { return nil }
        let fieldMessage = decoded.data?.fieldErrors?.date_of_birth?.first
        let lockedMessage = decoded.data?.code == "date_of_birth_locked_for_minor"
            ? (decoded.statusMessage ?? decoded.message) : nil
        guard let text = (fieldMessage ?? lockedMessage)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else { return nil }
        return .dateOfBirth(text)
    }

    // MARK: - Shared request helper

    private func accessToken() async throws -> String {
        if let tokenProviderOverride { return try await tokenProviderOverride() }
        return try await supabaseManager.client.auth.session.accessToken
    }

    private func post<B: Encodable>(path: String, method: String, body: B) async throws {
        guard let baseURL = baseURLOverride ?? SupabaseConfig.apiBaseURL else {
            logger.error("apiBaseURL not configured")
            throw ProfileServiceError.notConfigured
        }
        let url = baseURL.appendingPathComponent(path)
        let token = try await accessToken()

        var request = URLRequest(url: url)
        request.addClientHeaders()
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)

        logger.debug("ProfileService \(method) \(path)")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            logger.error("ProfileService network error: \(error.localizedDescription)")
            throw ProfileServiceError.networkError(error)
        }

        guard let http = response as? HTTPURLResponse else {
            throw ProfileServiceError.serverError("Invalid response.")
        }

        if http.statusCode == 429 {
            throw ProfileServiceError.tooManyAttempts
        }
        if http.statusCode == 401 {
            throw Self.isIncorrectPassword(body: data) ? ProfileServiceError.wrongPassword : .sessionExpired
        }
        if !(200..<300).contains(http.statusCode) {
            let body = String(data: data, encoding: .utf8) ?? "(unreadable)"
            logger.error("ProfileService failed (\(http.statusCode)): \(body, privacy: .private)")
            if let dobError = Self.dateOfBirthError(from: data) { throw dobError }
            throw ProfileServiceError.serverError("Request failed. Please try again.")
        }

        logger.info("ProfileService \(method) \(path) succeeded")
    }
}
