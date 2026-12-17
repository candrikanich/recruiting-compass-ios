import Foundation

enum EntityNameLookup {
  static func schoolNameMap(from schools: [School]) -> [String: String] {
    Dictionary(
      uniqueKeysWithValues: schools.map { ($0.id, $0.name) }
    )
  }

  static func coachNameMap(from coaches: [Coach]) -> [String: String] {
    Dictionary(
      uniqueKeysWithValues: coaches.map { ($0.id, $0.fullName) }
    )
  }

  static func schoolName(for schoolId: String?, in nameMap: [String: String]) -> String {
    guard let schoolId else { return "Unknown school" }
    return nameMap[schoolId] ?? "Unknown school"
  }

  static func coachName(for coachId: String?, in nameMap: [String: String]) -> String {
    guard let coachId else { return "Unknown coach" }
    return nameMap[coachId] ?? "Unknown coach"
  }
}
