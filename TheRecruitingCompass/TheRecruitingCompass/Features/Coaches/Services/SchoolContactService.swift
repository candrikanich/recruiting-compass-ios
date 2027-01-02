import Foundation
import OSLog
import Supabase

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "SchoolContact")

/// Whether anyone in the family has been in touch with anyone at a school. Mirrors web `useSchoolContact.ts`.
struct SchoolContactService: Sendable {
  private let hasRow: @Sendable (_ table: String, _ schoolId: String) async throws -> Bool

  init(supabaseManager: SupabaseManager = .shared) {
    hasRow = { table, schoolId in
      struct Row: Decodable { let id: String }
      let rows: [Row] = try await supabaseManager.client
        .from(table).select("id").eq("school_id", value: schoolId).limit(1).execute().value
      return !rows.isEmpty
    }
  }

  /// Test seam.
  init(hasRow: @escaping @Sendable (_ table: String, _ schoolId: String) async throws -> Bool) {
    self.hasRow = hasRow
  }

  /// Nil when it couldn't be checked, so nothing gets claimed about it.
  func isContacted(schoolId: String) async -> Bool? {
    var failed = false
    // A message opened with "Log this interaction" unticked is only in the second.
    for table in ["interactions", "athlete_messages"] {
      do {
        if try await hasRow(table, schoolId) { return true }
      } catch {
        logger.error("Check for school contact failed: \(error.localizedDescription)")
        failed = true
      }
    }
    return failed ? nil : false
  }
}
