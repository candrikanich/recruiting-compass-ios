import Foundation

/// Reads the user-facing sentence out of a Nitro/h3 error body, shared by every web-API client so none of them
/// shows a bare HTTP reason phrase.
enum ServerErrorMessage {
  /// Nitro fills `statusMessage` with the HTTP reason phrase when a route or middleware sets none (the rate-limit
  /// middleware, the body-size limit, an unhandled 500); that is not text to show.
  private static let genericReasonPhrases: Set<String> = [
    "bad request", "unauthorized", "forbidden", "not found", "conflict", "gone", "too many requests",
    "payload too large", "server error", "internal server error", "bad gateway", "service unavailable",
    "gateway timeout"
  ]

  /// h3 error bodies carry `message` (and `statusMessage`); anything else, or a bare HTTP reason phrase,
  /// is not safe to show.
  static func text(in data: Data) -> String? {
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
