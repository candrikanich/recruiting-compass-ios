import SwiftUI

/// Pure: renders text with `{{token}}` runs styled amber/bold so the preview shows what's
/// still missing. `nameOf` swaps each key for its plain name. Fails open — on a regex miss it returns the plain text unstyled.
enum UnresolvedTokenHighlighter {
  private static let pattern = #"\{\{(\w+)\}\}"#

  static func attributed(_ text: String, tokenColor: Color,
                         nameOf: ((String) -> String)? = nil) -> AttributedString {
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return AttributedString(text) }
    let ns = text as NSString
    var result = AttributedString()
    var last = 0
    for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
      result += AttributedString(ns.substring(with: NSRange(location: last, length: match.range.location - last)))
      let key = ns.substring(with: match.range(at: 1))
      var token = AttributedString(nameOf.map { "[\($0(key))]" } ?? ns.substring(with: match.range))
      token.foregroundColor = tokenColor
      token.font = .body.bold()
      result += token
      last = match.range.location + match.range.length
    }
    return result + AttributedString(ns.substring(from: last))
  }
}
