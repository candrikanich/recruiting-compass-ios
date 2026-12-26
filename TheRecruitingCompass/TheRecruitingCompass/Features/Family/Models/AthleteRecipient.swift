import Foundation

/// An athlete the signed-in user can save something for: themselves, or for a parent any athlete in any of their
/// families. Carries its own family, so saving never depends on which family or athlete the app is showing.
struct AthleteRecipient: Identifiable, Equatable, Sendable {
  let userId: String
  let familyUnitId: String
  let name: String
  /// Nil unless the parent has several families.
  let familyLabel: String?

  var id: String { "\(familyUnitId)/\(userId)" }
}
