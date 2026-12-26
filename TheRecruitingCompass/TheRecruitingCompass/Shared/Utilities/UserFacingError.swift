import Foundation
import Helpers
import Supabase

// MARK: - User-Facing Messages

/// Maps a thrown error to a fixed message safe to show the user.
///
/// `localizedDescription` is deliberately never returned: it carries server and framework wording
/// that is neither written for our users nor localized for them. Log it instead, and surface one of
/// these strings.
///
/// - Parameters:
///   - fallback: Returned when nothing more specific applies. Should name the failed action.
///   - notFound: Returned for HTTP 404. Pass `nil` where the caller has no meaningful "missing" case.
///   - secureConnectionFailed: Returned for TLS trust failures. Pass `nil` to treat them as `fallback`.
func userFacingMessage(
  for error: Error,
  fallback: String,
  notFound: String? = nil,
  secureConnectionFailed: String? = nil
) -> String {
  if let urlError = error as? URLError {
    switch urlError.code {
    case .notConnectedToInternet, .networkConnectionLost:
      return "No internet connection. Please check your connection."
    case .timedOut:
      return "That took too long. Check your connection and try again."
    case .serverCertificateHasBadDate, .serverCertificateUntrusted, .serverCertificateHasUnknownRoot,
         .serverCertificateNotYetValid:
      if let secureConnectionFailed { return secureConnectionFailed }
    default:
      break
    }
  }

  if let notFound, (error as NSError).code == 404 {
    return notFound
  }

  return fallback
}

// MARK: - Database Error Classification

/// Postgres SQLSTATE for `foreign_key_violation`, surfaced by PostgREST in `PostgrestError.code`.
private let postgresForeignKeyViolationCode = "23503"

/// True when a write failed because another table still references the row — the signal to retry as
/// a cascade delete.
///
/// The typed PostgREST code is the reliable, locale-independent signal. Message matching stays as a
/// fallback for errors that reach us untyped: ones a service layer wrapped, and ones a trigger
/// raised with a custom message rather than as a constraint violation.
func isForeignKeyViolation(_ error: Error) -> Bool {
  if let postgrestError = error as? PostgrestError {
    return postgrestError.code == postgresForeignKeyViolationCode
  }

  let message = error.localizedDescription.lowercased()
  return message.contains("foreign key")
    || message.contains("still referenced")
    || message.contains("cannot delete")
}

/// Raised by the database's own functions when a family's plan doesn't allow changes; PostgREST sends HTTP 402.
private let subscriptionRequiredCode = "PT402"

/// PostgREST's answer when a single-row update matched nothing, which is how a refused update looks.
private let noSingleRowCode = "PGRST116"

/// True when an update or delete found no row, because it was refused or because the item is already gone.
func matchedNothing(_ error: Error) -> Bool {
  error is NothingChangedError || (error as? PostgrestError)?.code == noSingleRowCode
}

/// True when the server turned a write down, in any of the ways it can: a permission error, the typed "subscription
/// required", or no error and nothing changed. Only meaningful for writes; a read can also find no row.
func isWriteRefused(_ error: Error) -> Bool {
  if error is NothingChangedError || isPermissionDenied(error) { return true }
  if let postgrestError = error as? PostgrestError {
    return [subscriptionRequiredCode, noSingleRowCode].contains(postgrestError.code)
  }
  switch error {
  case SchoolEnrichmentError.server(402), InboundDraftsAPIError.server(402), SchoolRecommendationError.serverError(402):
    return true
  default:
    return (error as? HTTPError)?.response.statusCode == 402
  }
}

/// Postgres SQLSTATE for `insufficient_privilege`, which PostgREST returns for an RLS denial.
private let postgresInsufficientPrivilegeCode = "42501"

/// True when the server refused the write for permission reasons (RLS denial / HTTP 403) rather than
/// because the network failed.
func isPermissionDenied(_ error: Error) -> Bool {
  if let postgrestError = error as? PostgrestError {
    return postgrestError.code == postgresInsufficientPrivilegeCode
  }
  if let httpError = error as? HTTPError {
    return httpError.response.statusCode == 403
  }
  return false
}

/// PostgREST's codes for a token it would not accept, all sent with HTTP 401.
private let rejectedTokenCodes: Set<String> = ["PGRST301", "PGRST302", "PGRST303"]

/// True when the server refused the caller (`isPermissionDenied`, or any 401), as opposed to failing to answer:
/// offline, a timeout or a 5xx says nothing about access, so saved data may still be shown.
func isAccessDenied(_ error: Error) -> Bool {
  if let code = (error as? PostgrestError)?.code, rejectedTokenCodes.contains(code) { return true }
  if (error as? HTTPError)?.response.statusCode == 401 { return true }
  return isPermissionDenied(error)
}
