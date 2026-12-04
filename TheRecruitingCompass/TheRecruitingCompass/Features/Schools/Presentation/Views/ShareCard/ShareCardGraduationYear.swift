import Foundation
import OSLog
import PostgREST
import Supabase

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "ShareCard")

/// Reads `users.graduation_year` for the share card's class-year fallback; a failed read just leaves it off.
enum ShareCardGraduationYear {
  private struct Row: Decodable {
    let graduationYear: Int?
    enum CodingKeys: String, CodingKey { case graduationYear = "graduation_year" }
  }

  static func fetch(userId: String) async -> Int? {
    do {
      let rows: [Row] = try await SupabaseManager.shared.client
        .from("users")
        .select("graduation_year")
        .eq("id", value: userId)
        .limit(1)
        .execute()
        .value
      return rows.first?.graduationYear
    } catch {
      logger.debug("Share card could not read users graduation year: \(error.localizedDescription)")
      return nil
    }
  }
}
