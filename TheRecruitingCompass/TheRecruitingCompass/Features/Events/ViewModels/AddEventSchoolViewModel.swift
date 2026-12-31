import Foundation
import OSLog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "AddEventSchoolViewModel")

/// Finds a school to add to an event: the family's own, a college from the search, or the name as typed.
/// Mirrors web `AddSchool.vue`.
@Observable
@MainActor
final class AddEventSchoolViewModel {
  nonisolated deinit {}

  struct SameSchool: Equatable {
    let saved: SavedSchool
    let college: String
  }

  static let savedShown = 8
  private static let searchMin = 3
  private static let nameMin = 2

  var query = "" {
    didSet {
      if query.count > EventSchools.nameMax { query = String(query.prefix(EventSchools.nameMax)) }
      if !typed.isEmpty { notice = nil }
    }
  }
  var draft = AttendanceDraft(checkedOn: .now)
  /// Set while asking whether a college is a school the family already has under another name.
  var sameSchool: SameSchool?
  private(set) var notice: String?
  private(set) var isSearching = false
  private(set) var didSearchFail = false
  private var results: [CollegeSearchResult] = []

  let writeGate = WriteGate()
  let list: EventSchoolsViewModel
  private let colleges: any CollegeScorecardManaging

  init(list: EventSchoolsViewModel, colleges: any CollegeScorecardManaging) {
    self.list = list
    self.colleges = colleges
  }

  var typed: String { EventSchools.tidied(query) }

  var savedMatches: [SavedSchool] {
    let matches = list.savedSchools.filter {
      !EventSchools.isListed(SchoolChoice(schoolId: $0.id, name: $0.name), in: list.rows)
        && (typed.isEmpty || $0.name.localizedCaseInsensitiveContains(typed))
    }
    // The event's own school, if it has one, is offered first.
    return matches.filter { $0.id == list.event.schoolId } + matches.filter { $0.id != list.event.schoolId }
  }

  var collegeMatches: [CollegeSearchResult] {
    guard typed.count >= Self.searchMin else { return [] }
    return results.filter { !isSaved($0.name) && !isListed($0.name) }
  }

  var isTypedListed: Bool { typed.count >= Self.nameMin && isListed(typed) }

  var canAddTyped: Bool {
    typed.count >= Self.nameMin && !isSaved(typed) && !isListed(typed)
      && !collegeMatches.contains { EventSchools.isSameName($0.name, typed) }
  }

  /// Run from a task that restarts with each change to what's typed, so an older search is cancelled.
  func search() async {
    didSearchFail = false
    guard typed.count >= Self.searchMin else {
      results = []
      isSearching = false
      return
    }
    isSearching = true
    do {
      try await Task.sleep(for: .milliseconds(300))
      let found = try await colleges.searchColleges(query: typed)
      try Task.checkCancellation()
      results = found
    } catch {
      // A cancelled search can fail with another error, and a newer one is already running.
      guard !Task.isCancelled else { return }
      logger.error("College search failed: \(error.localizedDescription)")
      results = []
      didSearchFail = true
    }
    isSearching = false
  }

  func choose(_ saved: SavedSchool) async {
    sameSchool = nil
    await add(SchoolChoice(schoolId: saved.id, name: saved.name))
  }

  /// "Ohio State" on their list and "Ohio State University" in the search share a website, but so do a university's
  /// campuses, so only the family can say.
  func choose(_ college: CollegeSearchResult) async {
    let host = EventSchools.host(of: college.website)
    if let host, let saved = list.savedSchools.first(where: { EventSchools.host(of: $0.website) == host }) {
      sameSchool = SameSchool(saved: saved, college: college.name)
    } else {
      await addName(college.name)
    }
  }

  func addName(_ name: String) async {
    sameSchool = nil
    await add(SchoolChoice(schoolId: nil, name: name))
  }

  private func add(_ school: SchoolChoice) async {
    guard await list.add(school, draft, gate: writeGate) else { return }
    query = ""
    results = []
    notice = String(localized: "\(school.name) added")
  }

  private func isSaved(_ name: String) -> Bool { list.savedSchools.contains { EventSchools.isSameName($0.name, name) } }

  private func isListed(_ name: String) -> Bool {
    EventSchools.isListed(SchoolChoice(schoolId: nil, name: name), in: list.rows)
  }
}
