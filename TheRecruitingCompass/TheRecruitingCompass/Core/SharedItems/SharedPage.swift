import Foundation

/// What Safari showed on a shared web page. It stays on the phone: only the fields the user saves are ever sent.
struct SharedPage: Codable, Equatable, Sendable {
  let title: String
  let headings: [String]
  let text: String
}
