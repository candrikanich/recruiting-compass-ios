import Foundation

/// GET /api/schools/metadata-lookup: public facts about a school by name. Reads nothing of the family's and saves
/// nothing.
struct SchoolMetadataLookup: Sendable {
  let baseURL: URL?
  let accessToken: @Sendable () async throws -> String
  let send: @Sendable (URLRequest) async throws -> (Data, URLResponse)

  static let live = SchoolMetadataLookup(
    baseURL: SupabaseConfig.apiBaseURL,
    accessToken: { try await AccountToken.current(in: .shared).accessToken },
    send: { try await URLSession.shared.data(for: $0) })

  /// The city tells apart names like "Kent State University at Kent".
  func athleticsSite(name: String, city: String?) async throws -> String? {
    guard let baseURL,
          var components = URLComponents(
            url: baseURL.appendingPathComponent("api/schools/metadata-lookup"), resolvingAgainstBaseURL: false)
    else { throw URLError(.badURL) }
    components.queryItems = [URLQueryItem(name: "name", value: name), URLQueryItem(name: "city", value: city ?? "")]
    guard let url = components.url else { throw URLError(.badURL) }

    var request = URLRequest(url: url)
    request.addClientHeaders()
    request.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization")
    let (data, response) = try await send(request)
    guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
    return try JSONDecoder().decode(Response.self, from: data).data.athleticsUrl
  }

  private struct Response: Decodable {
    struct Metadata: Decodable { let athleticsUrl: String? }
    let data: Metadata
  }
}
