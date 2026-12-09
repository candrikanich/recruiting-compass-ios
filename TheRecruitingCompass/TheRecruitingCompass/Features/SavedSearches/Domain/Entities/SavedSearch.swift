import Foundation

/// A row of `public.saved_searches`: one user's saved search within one family. Column names match web's
/// `SavedSearch` (`types/models.ts`); that shape is the contract.
struct SavedSearch: Codable, Identifiable, Sendable, Equatable {
  let id: String
  let userId: String
  let familyUnitId: String
  let name: String
  let description: String?
  let query: String
  let searchType: SavedSearchType
  let filters: SavedSearchFilters
  let isFavorite: Bool
  let useCount: Int
  let lastUsedAt: String?
  let createdAt: String
  let updatedAt: String

  enum CodingKeys: String, CodingKey {
    case id, name, description, query, filters
    case userId = "user_id"
    case familyUnitId = "family_unit_id"
    case searchType = "search_type"
    case isFavorite = "is_favorite"
    case useCount = "use_count"
    case lastUsedAt = "last_used_at"
    case createdAt = "created_at"
    case updatedAt = "updated_at"
  }

  init(
    id: String, userId: String, familyUnitId: String, name: String, description: String? = nil,
    query: String = "", searchType: SavedSearchType = .all, filters: SavedSearchFilters = SavedSearchFilters(),
    isFavorite: Bool = false, useCount: Int = 0, lastUsedAt: String? = nil,
    createdAt: String = "", updatedAt: String = ""
  ) {
    self.id = id
    self.userId = userId
    self.familyUnitId = familyUnitId
    self.name = name
    self.description = description
    self.query = query
    self.searchType = searchType
    self.filters = filters
    self.isFavorite = isFavorite
    self.useCount = useCount
    self.lastUsedAt = lastUsedAt
    self.createdAt = createdAt
    self.updatedAt = updatedAt
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    id = try container.decode(String.self, forKey: .id)
    userId = try container.decode(String.self, forKey: .userId)
    familyUnitId = try container.decode(String.self, forKey: .familyUnitId)
    name = try container.decode(String.self, forKey: .name)
    description = try container.decodeIfPresent(String.self, forKey: .description)
    query = try container.decodeIfPresent(String.self, forKey: .query) ?? ""
    searchType = (try? container.decodeIfPresent(SavedSearchType.self, forKey: .searchType)) ?? .all
    filters = (try? container.decodeIfPresent(SavedSearchFilters.self, forKey: .filters)) ?? SavedSearchFilters()
    isFavorite = try container.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
    useCount = try container.decodeIfPresent(Int.self, forKey: .useCount) ?? 0
    lastUsedAt = try container.decodeIfPresent(String.self, forKey: .lastUsedAt)
    createdAt = try container.decode(String.self, forKey: .createdAt)
    updatedAt = try container.decode(String.self, forKey: .updatedAt)
  }
}

extension Collection where Element == SavedSearch {
  /// What the iOS UI shows: interactions, metrics and unknown types are kept in the data but hidden here.
  var visibleOnIOS: [SavedSearch] { filter { $0.searchType.isSupportedOnIOS } }
}

/// What a caller supplies to save a search. The owner and family are never part of it: the repository adds
/// the active family itself, so no caller can write into another one.
struct SavedSearchDraft: Sendable, Equatable {
  var name: String
  var description: String?
  var query: String
  var searchType: SavedSearchType
  var filters: SavedSearchFilters

  init(
    name: String, description: String? = nil, query: String = "",
    searchType: SavedSearchType = .all, filters: SavedSearchFilters = SavedSearchFilters()
  ) {
    self.name = name
    self.description = description
    self.query = query
    self.searchType = searchType
    self.filters = filters
  }
}
