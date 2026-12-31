import Foundation

extension String {
  /// What two program notes have in common once case, spacing and punctuation are set aside, so a changed
  /// comma doesn't pass as a new reason. Mirrors web `domain/outreach/programNoteKey.ts`.
  var programNoteKey: String {
    let words = String(String.UnicodeScalarView(
      precomposedStringWithCompatibilityMapping.lowercased().unicodeScalars.filter(\.isLetterMarkOrNumber)))
    // A note of only symbols has no words to compare.
    return words.isEmpty ? trimmingCharacters(in: .whitespacesAndNewlines) : words
  }
}

private extension Unicode.Scalar {
  var isLetterMarkOrNumber: Bool {
    switch properties.generalCategory {
    case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
         .nonspacingMark, .spacingMark, .enclosingMark,
         .decimalNumber, .letterNumber, .otherNumber: return true
    default: return false
    }
  }
}
