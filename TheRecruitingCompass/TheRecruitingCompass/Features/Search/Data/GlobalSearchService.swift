import Foundation
import OSLog
import Supabase

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "GlobalSearch")

/// Server-side search for one record type. Columns and scoping match the web Search page.
protocol GlobalSearching: Sendable {
  func search(_ type: SearchResultType, text: String, context: SearchContext) async throws -> [GlobalSearchHit]
}

final class GlobalSearchServiceImpl: GlobalSearching, Sendable {
  static let limit = 20
  private let supabaseManager: SupabaseManager

  init(supabaseManager: SupabaseManager = .shared) {
    self.supabaseManager = supabaseManager
  }

  func search(_ type: SearchResultType, text: String, context: SearchContext) async throws -> [GlobalSearchHit] {
    let words = SearchQuery.words(text)
    guard !words.isEmpty else { return [] }
    let phrase = words.joined(separator: " ")
    do {
      switch type {
      case .schools: return try await schools(phrase, familyUnitId: context.familyUnitId)
      case .coaches: return try await coaches(words, familyUnitId: context.familyUnitId)
      case .interactions: return try await interactions(phrase, familyUnitId: context.familyUnitId)
      case .events:
        guard let userId = context.eventsUserId else { return [] }
        return try await events(phrase, userId: userId)
      }
    } catch {
      // Each keystroke cancels the search in flight; only real failures are worth a log line.
      if !(error is CancellationError || (error as? URLError)?.code == .cancelled) {
        logger.error("search \(type.rawValue) failed: \(String(describing: error))")
      }
      throw error
    }
  }

  private var client: SupabaseClient { supabaseManager.client }

  private func schools(_ phrase: String, familyUnitId: String) async throws -> [GlobalSearchHit] {
    let rows: [SearchSchoolRow] = try await client.from("schools")
      .select("id,name,location,city,state")
      .eq("family_unit_id", value: familyUnitId)
      .or(SearchQuery.anyColumnContains(["name", "location", "city", "state"], term: phrase))
      .order("name")
      .limit(Self.limit)
      .execute()
      .value
    return rows.map { $0.hit }
  }

  /// Every word has to match one of the columns, so "jane smith" finds Jane Smith but not every Jane.
  private func coaches(_ words: [String], familyUnitId: String) async throws -> [GlobalSearchHit] {
    var query = client.from("coaches")
      .select("id,first_name,last_name,position")
      .eq("family_unit_id", value: familyUnitId)
    for word in words {
      query = query.or(SearchQuery.anyColumnContains(["first_name", "last_name", "email", "phone"], term: word))
    }
    let rows: [SearchCoachRow] = try await query.order("last_name").limit(Self.limit).execute().value
    return rows.map { $0.hit }
  }

  private func interactions(_ phrase: String, familyUnitId: String) async throws -> [GlobalSearchHit] {
    let rows: [SearchInteractionRow] = try await client.from("interactions")
      .select("id,subject,type,occurred_at")
      .eq("family_unit_id", value: familyUnitId)
      .or(SearchQuery.anyColumnContains(["subject", "content"], term: phrase))
      .order("occurred_at", ascending: false)
      .limit(Self.limit)
      .execute()
      .value
    return rows.map { $0.hit }
  }

  private func events(_ phrase: String, userId: String) async throws -> [GlobalSearchHit] {
    let rows: [SearchEventRow] = try await client.from("events")
      .select("id,name,type,start_date,location")
      .eq("user_id", value: userId)
      .or(SearchQuery.anyColumnContains(["name", "location", "city", "description"], term: phrase))
      .order("start_date", ascending: false)
      .limit(Self.limit)
      .execute()
      .value
    return rows.map { $0.hit }
  }
}

// MARK: - Rows

struct SearchSchoolRow: Decodable {
  let id: String
  let name: String
  let location: String?
  let city: String?
  let state: String?

  var hit: GlobalSearchHit {
    let place = location.flatMap { $0.isEmpty ? nil : $0 }
      ?? [city, state].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    return GlobalSearchHit(type: .schools, recordId: id, title: name, subtitle: place.isEmpty ? nil : place)
  }
}

struct SearchCoachRow: Decodable {
  let id: String
  let firstName: String?
  let lastName: String?
  let position: String?

  enum CodingKeys: String, CodingKey {
    case id, position
    case firstName = "first_name"
    case lastName = "last_name"
  }

  var hit: GlobalSearchHit {
    let name = [firstName, lastName].compactMap { $0 }.joined(separator: " ")
    return GlobalSearchHit(type: .coaches, recordId: id, title: name.isEmpty ? String(localized: "Coach") : name, subtitle: position)
  }
}

struct SearchInteractionRow: Decodable {
  let id: String
  let subject: String?
  let type: String
  let occurredAt: String?

  enum CodingKeys: String, CodingKey {
    case id, subject, type
    case occurredAt = "occurred_at"
  }

  var hit: GlobalSearchHit {
    let typeName = InteractionType(rawValue: type)?.displayName ?? type.capitalized
    let title = subject.flatMap { $0.isEmpty ? nil : $0 } ?? typeName
    let date = occurredAt.map { DateFormatting.isoDateString(String($0.prefix(10))) }
    let subtitle = [subject == nil ? nil : typeName, date].compactMap { $0 }.joined(separator: " · ")
    return GlobalSearchHit(type: .interactions, recordId: id, title: title, subtitle: subtitle.isEmpty ? nil : subtitle)
  }
}

struct SearchEventRow: Decodable {
  let id: String
  let name: String
  let type: String
  let startDate: String
  let location: String?

  enum CodingKeys: String, CodingKey {
    case id, name, type, location
    case startDate = "start_date"
  }

  var hit: GlobalSearchHit {
    let subtitle = [DateFormatting.isoDateString(startDate), location].compactMap { $0 }.filter { !$0.isEmpty }
    return GlobalSearchHit(type: .events, recordId: id, title: name, subtitle: subtitle.joined(separator: " · "))
  }
}
