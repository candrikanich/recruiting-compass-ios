import Foundation

/// What another app handed to the share extension, before the user saves it as a `SharedItem`.
enum SharedContent: Equatable, Sendable {
  /// `page` is nil when the app passed only a link, as most browsers other than Safari do.
  case link(URL, title: String, page: SharedPage?)
  case pdf(URL)
  /// A PDF open in Safari. With a page script in the extension, Safari sends only the script's result, never the file.
  case pdfInSafari

  init?(link url: URL, title: String) {
    guard Self.isWebAddress(url) else { return nil }
    self = .link(url, title: Self.title(title, for: url), page: nil)
  }

  /// What `SharePageCapture.js` returned from the Safari page.
  init?(javaScriptResults results: [String: Any]) {
    guard let url = (results["url"] as? String).flatMap({ URL(string: $0) }), Self.isWebAddress(url) else { return nil }
    if results["isPDF"] as? Bool == true {
      self = .pdfInSafari
      return
    }
    let title = Self.title(results["title"] as? String ?? "", for: url)
    self = .link(url, title: title, page: SharedPage(
      title: title, headings: results["headings"] as? [String] ?? [], text: results["text"] as? String ?? ""))
  }

  var title: String {
    switch self {
    case .link(_, let title, _): return title
    case .pdf(let file): return file.deletingPathExtension().lastPathComponent
    case .pdfInSafari: return ""
    }
  }

  /// What it can be saved as, best guess first.
  var kinds: [SharedItem.Kind] {
    switch self {
    case .link(let url, _, _): return VideoLinkPlatform(host: url.host()) == .other ? [.event, .video] : [.video, .event]
    case .pdf, .pdfInSafari: return [.document]
    }
  }

  private static func isWebAddress(_ url: URL) -> Bool {
    ["http", "https"].contains(url.scheme?.lowercased()) && url.host() != nil
  }

  private static func title(_ title: String, for url: URL) -> String {
    let words = title.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    return words.isEmpty ? url.host() ?? "" : words
  }
}
