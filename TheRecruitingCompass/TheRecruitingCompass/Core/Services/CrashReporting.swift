import Foundation
import OSLog
import Sentry

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "CrashReporting")

/// Sentry crash + app-hang reporting. Deliberately anonymous: no user id, no PII, no performance tracing,
/// which keeps the App Privacy label at "Crash Data / Other Diagnostic Data — not linked to you".
enum CrashReporting {
  /// `SentryDSN` exists only in the Release Info.plist, populated from the `SENTRY_DSN` build setting.
  static func dsn(from infoDictionary: [String: Any]?) -> String? {
    guard let value = infoDictionary?["SentryDSN"] as? String else { return nil }
    let dsn = value.trimmingCharacters(in: .whitespaces)
    // An unset build setting can survive as the literal "$(SENTRY_DSN)".
    guard !dsn.isEmpty, !dsn.hasPrefix("$(") else { return nil }
    return dsn
  }

  /// An RPC failure on the dashboard, where the app falls back to per-table reads. Sends the error's type only: the
  /// description of a server or decode error can echo row contents or ids, and this stays anonymous.
  static func reportDashboardSummaryFailure(_ error: Error) {
    guard dashboardSummaryReported.withLock({ let first = !$0; $0 = true; return first }) else { return }
    SentrySDK.capture(message: dashboardSummaryFailureMessage(error))
  }

  /// One report per app session: a missing function on prod would otherwise fail on every load.
  private static let dashboardSummaryReported = OSAllocatedUnfairLock(initialState: false)

  static func dashboardSummaryFailureMessage(_ error: Error) -> String {
    fallbackMessage("dashboard_summary_v1", error)
  }

  /// The family bootstrap embed or the athlete overview failed and the app is on the per-table path. Same
  /// field-path-only message as the summary RPC, one report per session per path.
  static func reportDashboardFallback(
    _ path: DashboardFallbackPath,
    _ error: Error,
    reported: OSAllocatedUnfairLock<Set<DashboardFallbackPath>> = dashboardFallbackReported,
    capture: (String) -> Void = { SentrySDK.capture(message: $0) }
  ) {
    guard reported.withLock({ $0.insert(path).inserted }) else { return }
    capture(fallbackMessage(path.rawValue, error))
  }

  enum DashboardFallbackPath: String, Hashable, Sendable {
    case familyBootstrap = "family bootstrap embed"
    case athleteOverview = "athlete overview"
    /// No fallback here: the "Since you were away" card is left out.
    case dashboardVisit = "dashboard visit"
    /// The Parent Playbook card or screen. Never says which tip.
    case parentTip = "parent tip"
  }

  private static let dashboardFallbackReported = OSAllocatedUnfairLock(initialState: Set<DashboardFallbackPath>())

  /// The error's type and, for a decode failure, the coding path (keys and indexes, never values).
  static func fallbackMessage(_ label: String, _ error: Error) -> String {
    var message = "\(label) failed: \(String(describing: type(of: error)))"
    if let decoding = error as? DecodingError {
      let path = decodingContext(decoding).codingPath.map { $0.intValue.map { "[\($0)]" } ?? $0.stringValue }
      message += " at " + (path.isEmpty ? "root" : path.joined(separator: "."))
    }
    return message
  }

  private static func decodingContext(_ error: DecodingError) -> DecodingError.Context {
    switch error {
    case .typeMismatch(_, let context), .valueNotFound(_, let context),
         .keyNotFound(_, let context), .dataCorrupted(let context):
      return context
    @unknown default:
      return DecodingError.Context(codingPath: [], debugDescription: "")
    }
  }

  /// Deliberate crash to confirm Sentry receives and symbolicates reports. Callers must gate on `TestFlightGate`.
  static func triggerTestCrash() {
    SentrySDK.crash()
  }

  /// Call once at launch, before anything else can crash. No-ops without a DSN (Debug, local builds).
  static func start(infoDictionary: [String: Any]? = Bundle.main.infoDictionary) {
    guard let dsn = dsn(from: infoDictionary) else {
      logger.info("SENTRY_DSN not configured — crash reporting disabled")
      return
    }
    SentrySDK.start { options in
      options.dsn = dsn
      options.sendDefaultPii = false
      options.enableAppHangTracking = true
      options.attachScreenshot = false
      options.attachViewHierarchy = false
      // Request URLs carry secrets in their paths (e.g. /api/family/invite/<token>/accept) and Sentry's
      // sanitizer only strips query strings, so no network breadcrumbs or failed-request events.
      options.enableNetworkBreadcrumbs = false
      options.enableCaptureFailedRequests = false
      // Session tracking sends a per-install id on every launch — a Device ID the privacy label doesn't
      // declare. Crash rates come from Xcode Organizer instead.
      options.enableAutoSessionTracking = false
    }
  }
}
