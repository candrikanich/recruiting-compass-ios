import Foundation

/// Reads Swift source the way the compiler tokenises it, for tests that assert on what a file really contains.
///
/// Comments are dropped and every string literal (plain, raw `#"…"#`, multi-line `"""`, with interpolation)
/// is replaced by `"⟦n⟧"`, its text kept in `literals[n]`. Text inside a comment or a string therefore can never
/// satisfy or hide a match on `code`. Conditional-compilation directives are NOT evaluated: guards ban `#if`.
enum SwiftSourceLexer {
  struct Lexed {
    /// Source with comments removed and string literals replaced by `"⟦n⟧"`.
    let code: String
    let literals: [String]

    /// `code` with all whitespace runs collapsed, so layout changes don't matter.
    var normalized: String {
      code.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// The text of the string literal a `"⟦n⟧"` placeholder stands for.
    func literal(at placeholderIndex: String) -> String? {
      Int(placeholderIndex).flatMap { literals.indices.contains($0) ? literals[$0] : nil }
    }
  }

  static func lex(_ source: String) -> Lexed {
    var scanner = Scanner(chars: Array(source))
    var code = ""
    scanner.scanCode(into: &code, untilUnmatchedParen: false)
    return Lexed(code: code, literals: scanner.literals)
  }

  private struct Scanner {
    let chars: [Character]
    var index = 0
    var literals: [String] = []

    init(chars: [Character]) { self.chars = chars }

    private func peek(_ offset: Int = 0) -> Character? {
      chars.indices.contains(index + offset) ? chars[index + offset] : nil
    }

    private func hasPrefix(_ text: String, at offset: Int = 0) -> Bool {
      let expected = Array(text)
      return expected.indices.allSatisfy { peek(offset + $0) == expected[$0] }
    }

    /// Scans code, appending it to `output`. With `untilUnmatchedParen`, stops after the `)` that closes an
    /// interpolation, leaving it consumed.
    mutating func scanCode(into output: inout String, untilUnmatchedParen: Bool) {
      var depth = 0
      while let char = peek() {
        if hasPrefix("//") {
          while let next = peek(), next != "\n" { index += 1 }
        } else if hasPrefix("/*") {
          skipBlockComment()
          output.append(" ")
        } else if let opening = stringOpening() {
          let text = scanString(opening)
          output.append("\"⟦\(literals.count)⟧\"")
          literals.append(text)
        } else {
          index += 1
          if untilUnmatchedParen {
            if char == "(" { depth += 1 }
            if char == ")" {
              if depth == 0 { return }
              depth -= 1
            }
          }
          output.append(char)
        }
      }
    }

    private mutating func skipBlockComment() {
      var nesting = 0
      while peek() != nil {
        if hasPrefix("/*") {
          nesting += 1
          index += 2
        } else if hasPrefix("*/") {
          nesting -= 1
          index += 2
          if nesting == 0 { return }
        } else {
          index += 1
        }
      }
    }

    private struct Opening {
      let hashes: Int
      let multiline: Bool
      let length: Int
    }

    /// `"`, `"""`, `#"`, `##"""` … at the cursor, or nil when the cursor is not at a string literal.
    private func stringOpening() -> Opening? {
      var hashes = 0
      while peek(hashes) == "#" { hashes += 1 }
      guard peek(hashes) == "\"" else { return nil }
      let multiline = peek(hashes + 1) == "\"" && peek(hashes + 2) == "\""
      return Opening(hashes: hashes, multiline: multiline, length: hashes + (multiline ? 3 : 1))
    }

    private mutating func scanString(_ opening: Opening) -> String {
      index += opening.length
      let hashes = String(repeating: "#", count: opening.hashes)
      let closing = (opening.multiline ? "\"\"\"" : "\"") + hashes
      let interpolation = "\\" + hashes + "("
      let escape = "\\" + hashes
      var text = ""
      while let char = peek() {
        if hasPrefix(closing) {
          index += closing.count
          return text
        }
        if hasPrefix(interpolation) {
          index += interpolation.count
          var inner = ""
          scanCode(into: &inner, untilUnmatchedParen: true)
          text += interpolation + inner + ")"
        } else if hasPrefix(escape), let escaped = peek(escape.count) {
          text.append(escape + String(escaped))
          index += escape.count + 1
        } else {
          text.append(char)
          index += 1
        }
      }
      return text
    }
  }
}
