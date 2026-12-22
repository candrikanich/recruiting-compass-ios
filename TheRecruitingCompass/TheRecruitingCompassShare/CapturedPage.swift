import Foundation

/// What Safari hands over for one shared page. Nothing here is saved or sent anywhere.
struct CapturedPage: Sendable, Equatable {
  let url: String
  let title: String
  let headings: [String]
  let structuredData: [String]
  let text: String
  let frameCount: Int
  /// False when the sharing app passed only a link, so there is no page text to read.
  let hasPageContent: Bool

  init(javaScriptResults results: [String: Any]) {
    url = results["url"] as? String ?? ""
    title = results["title"] as? String ?? ""
    headings = results["headings"] as? [String] ?? []
    structuredData = results["structuredData"] as? [String] ?? []
    text = results["text"] as? String ?? ""
    frameCount = (results["frameCount"] as? NSNumber)?.intValue ?? 0
    hasPageContent = true
  }

  init(url: String, title: String) {
    self.url = url
    self.title = title
    headings = []
    structuredData = []
    text = ""
    frameCount = 0
    hasPageContent = false
  }

  var lines: [String] {
    text.components(separatedBy: .newlines)
      .map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { !$0.isEmpty }
  }

  var dateLines: [String] { Self.matches(in: lines, pattern: Self.datePattern) }
  var costLines: [String] { Self.matches(in: lines, pattern: #"\$\s?\d"#) }

  /// Plain-text summary to paste into the test log.
  var report: String {
    """
    URL: \(url)
    TITLE: \(title)
    PAGE CONTENT: \(hasPageContent ? "yes" : "no, link only") | \(text.count) characters | \(frameCount) iframes
    HEADINGS: \(headings.joined(separator: " | "))
    STRUCTURED DATA BLOCKS: \(structuredData.count)
    DATE LINES:
    \(dateLines.joined(separator: "\n"))
    COST LINES:
    \(costLines.joined(separator: "\n"))
    FIRST TEXT:
    \(String(text.prefix(3000)))
    """
  }

  private static let datePattern =
    #"\b(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?\s+\d{1,2}\b|\b\d{1,2}/\d{1,2}/(?:20)?\d{2}\b"#

  private static func matches(in lines: [String], pattern: String) -> [String] {
    let found = lines.filter { $0.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }
    return found.prefix(25).map { String($0.prefix(200)) }
  }
}
