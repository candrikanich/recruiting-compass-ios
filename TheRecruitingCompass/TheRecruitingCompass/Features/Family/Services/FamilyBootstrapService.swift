import Foundation
import Supabase

/// The pre-dashboard family read in one round trip.
protocol FamilyBootstrapFetching: Sendable {
  func fetchBootstrap(userId: String) async throws -> FamilyBootstrap
}

enum FamilyBootstrapError: Error {
  /// The users row came back empty: the per-table path decides what that means for the account.
  case missingUser
}

final class FamilyBootstrapService: FamilyBootstrapFetching, Sendable {
  private let supabaseManager: SupabaseManager
  private let clientOverride: SupabaseClient?

  /// `client` lets tests point the real query at a stubbed URLSession.
  init(supabaseManager: SupabaseManager = .shared, client: SupabaseClient? = nil) {
    self.supabaseManager = supabaseManager
    self.clientOverride = client
  }

  /// Web's `BOOTSTRAP_SELECT` (web#2303) plus the columns iOS's `FamilyUnit` and `FamilyMemberUser` read
  /// (`FamilyUnit.homeLatitude`/`homeLongitude` have no column, so they stay nil, as under `select()`). It leaves
  /// out `family_units.pending_player_details`, which `/api/family/pending-athlete` deliberately minimises.
  static let select =
    "id, email, full_name, role, "
    + "family_members(id, user_id, family_unit_id, role, added_at, "
    + "family_units(id, created_by_user_id, family_name, family_code, code_generated_at, created_at, updated_at, "
    + "family_members(id, user_id, family_unit_id, role, added_at, "
    + "users(id, email, full_name, role, graduation_year))))"

  /// The per-table reads' orders: memberships newest first, a family's members oldest first.
  static let orderings: [(referencedTable: String, ascending: Bool)] = [
    ("family_members", false),
    ("family_members.family_units.family_members", true)
  ]

  func fetchBootstrap(userId: String) async throws -> FamilyBootstrap {
    var builder: PostgrestTransformBuilder = (clientOverride ?? supabaseManager.client)
      .from("users")
      .select(Self.select)
      .eq("id", value: userId)
    for ordering in Self.orderings {
      builder = builder.order("added_at", ascending: ordering.ascending, referencedTable: ordering.referencedTable)
    }
    let rows: [FamilyBootstrapRow] = try await builder.limit(1).execute().value
    guard let row = rows.first else { throw FamilyBootstrapError.missingUser }
    return FamilyBootstrap(row: row)
  }
}
