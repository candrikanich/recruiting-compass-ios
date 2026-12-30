import Foundation

/// The school the first-coach step can name: the favorite, else the only one. With several and no favorite the
/// person has to choose.
///
/// Web uses the same rule (`domain/onboarding/firstCoachSchool.ts`). Both run `coachStep` in the next-up and
/// parent-day-one fixtures, so change both or neither.
struct FirstCoachSchool: Equatable, Sendable {
  struct Candidate: Decodable, Sendable {
    let id: String
    let name: String
    let isFavorite: Bool?

    enum CodingKeys: String, CodingKey {
      case id, name
      case isFavorite = "is_favorite"
    }
  }

  let id: String
  let name: String

  var stepTitle: String { String(localized: "Add a coach from \(name)") }

  static func pick(from schools: [Candidate]) -> FirstCoachSchool? {
    let school = schools.first { $0.isFavorite == true } ?? (schools.count == 1 ? schools.first : nil)
    return school.map { FirstCoachSchool(id: $0.id, name: $0.name) }
  }
}
