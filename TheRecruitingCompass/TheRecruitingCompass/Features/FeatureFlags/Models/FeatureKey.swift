import Foundation

/// Raw values are the server contract (`app_config.ios_disabled_features`) and are permanent once shipped:
/// older builds in the wild only recognise the keys they were built with.
enum FeatureKey: String, CaseIterable, Sendable {
  case inboundDrafts = "inbound_drafts"
  case guardianClaim = "guardian_claim"
  case familyInvites = "family_invites"
  case athleteMessages = "athlete_messages"
  /// Hides every purchase surface. Builds before the paywall ignore the key, so it is safe to set early.
  case paywall = "paywall"
  /// Reads the dashboard body from the `dashboard_summary_v1` RPC. Off falls back to the per-table reads.
  case dashboardSummaryRPC = "dashboard_summary_rpc"
  /// Reads the family (memberships, unit, members) in one embedded select. Off falls back to the per-table reads.
  case dashboardBootstrapEmbed = "dashboard_bootstrap_embed"
  /// Reads the timeline card from `/api/dashboard/athlete-overview`. Off falls back to the three athlete routes.
  case athleteOverview = "athlete_overview"
  /// Items shared from other apps. Off hides the list; it can't remove the app from the system share sheet.
  case shareInbox = "share_inbox"
  /// Shows the last dashboard from the device while the refresh runs. Off reads and writes no cache.
  case dashboardCache = "dashboard_cache"

  /// A key that fails closed reads as off until a server answer that does not list it exists (fresh this launch or
  /// persisted from an earlier one). Only `paywall` does: a purchase surface or a started purchase SDK before the
  /// server has said it is on can charge a family for access the server will not grant. Every other key fails open.
  var failsClosed: Bool {
    self == .paywall
  }
}
