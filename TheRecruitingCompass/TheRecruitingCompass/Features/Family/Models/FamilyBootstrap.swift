import Foundation

/// Everything `FamilyManager` reads before the dashboard, from the one embedded select web uses since web#2303:
/// the user's memberships, each family's unit row and every member with their profile. Replaces the
/// memberships + users + players + unit + members chain (five or six requests, three or four deep).
struct FamilyBootstrap: Sendable {
  /// Most recently joined first, as `FamilyManaging.getMemberships`.
  let memberships: [FamilyMember]
  let players: [FamilyPlayer]
  private let families: [String: Family]

  struct Family: Sendable {
    let unit: FamilyUnit?
    let members: [FamilyMember]
  }

  /// nil for a family the read did not carry; the caller reads that family the per-table way.
  func family(id: String) -> Family? { families[id] }

  init(memberships: [FamilyMember], players: [FamilyPlayer], families: [String: Family]) {
    self.memberships = memberships
    self.players = players
    self.families = families
  }
}

/// The wire shape of the embedded select: `users?select=…,family_members(…,family_units(…,family_members(…,users(…))))`.
/// Field names are the server contract; a drift surfaces as a `DecodingError` whose coding path (never a value) is
/// what Sentry gets.
struct FamilyBootstrapRow: Decodable, Sendable {
  let id: String
  let email: String
  let fullName: String?
  let role: String
  let familyMembers: [Membership]?

  struct Membership: Decodable, Sendable {
    let id: String
    let userId: String
    let familyUnitId: String
    let role: String
    let addedAt: String?
    let familyUnits: Unit?

    enum CodingKeys: String, CodingKey {
      case id, role
      case userId = "user_id"
      case familyUnitId = "family_unit_id"
      case addedAt = "added_at"
      case familyUnits = "family_units"
    }
  }

  struct Unit: Decodable, Sendable {
    let id: String
    let createdByUserId: String
    let familyName: String?
    let familyCode: String?
    let codeGeneratedAt: String?
    let createdAt: String?
    let updatedAt: String?
    let homeLatitude: Double?
    let homeLongitude: Double?
    let familyMembers: [CoMember]?

    enum CodingKeys: String, CodingKey {
      case id
      case createdByUserId = "created_by_user_id"
      case familyName = "family_name"
      case familyCode = "family_code"
      case codeGeneratedAt = "code_generated_at"
      case createdAt = "created_at"
      case updatedAt = "updated_at"
      case homeLatitude = "home_latitude"
      case homeLongitude = "home_longitude"
      case familyMembers = "family_members"
    }
  }

  struct CoMember: Decodable, Sendable {
    let id: String
    let userId: String
    let familyUnitId: String
    let role: String
    let addedAt: String?
    let users: CoMemberUser?

    enum CodingKeys: String, CodingKey {
      case id, role, users
      case userId = "user_id"
      case familyUnitId = "family_unit_id"
      case addedAt = "added_at"
    }
  }

  struct CoMemberUser: Decodable, Sendable {
    let id: String
    let email: String
    let fullName: String?
    let role: String
    let graduationYear: Int?

    enum CodingKeys: String, CodingKey {
      case id, email, role
      case fullName = "full_name"
      case graduationYear = "graduation_year"
    }
  }

  enum CodingKeys: String, CodingKey {
    case id, email, role
    case fullName = "full_name"
    case familyMembers = "family_members"
  }
}

extension FamilyBootstrap {
  /// Shapes the row exactly as the per-table reads would: the same member and unit values, with the signed-in
  /// user's own profile on each membership. The server orders the rows (`FamilyBootstrapService.orderings`).
  init(row: FamilyBootstrapRow) {
    let me = FamilyMemberUser(id: row.id, email: row.email, fullName: row.fullName, role: row.role)
    let rows = row.familyMembers ?? []
    var players: [FamilyPlayer] = []
    var families: [String: Family] = [:]
    for membership in rows {
      guard let unit = membership.familyUnits else {
        families[membership.familyUnitId] = Family(unit: nil, members: [])
        continue
      }
      let coMembers = unit.familyMembers ?? []
      players += coMembers.filter { $0.role == UserRole.player.rawValue }
        .map { FamilyPlayer(familyUnitId: unit.id, graduationYear: $0.users?.graduationYear) }
      families[membership.familyUnitId] = Family(
        unit: FamilyUnit(
          id: unit.id, createdByUserId: unit.createdByUserId, familyName: unit.familyName,
          familyCode: unit.familyCode, codeGeneratedAt: unit.codeGeneratedAt, createdAt: unit.createdAt,
          updatedAt: unit.updatedAt, homeLatitude: unit.homeLatitude, homeLongitude: unit.homeLongitude
        ),
        members: coMembers.map { member in
          FamilyMember(
            id: member.id, userId: member.userId, familyUnitId: member.familyUnitId, role: member.role,
            addedAt: member.addedAt,
            user: member.users.map {
              FamilyMemberUser(id: $0.id, email: $0.email, fullName: $0.fullName, role: $0.role)
            }
          )
        }
      )
    }
    self.init(
      memberships: rows.map {
        FamilyMember(
          id: $0.id, userId: $0.userId, familyUnitId: $0.familyUnitId, role: $0.role, addedAt: $0.addedAt, user: me
        )
      },
      players: players,
      families: families
    )
  }
}
