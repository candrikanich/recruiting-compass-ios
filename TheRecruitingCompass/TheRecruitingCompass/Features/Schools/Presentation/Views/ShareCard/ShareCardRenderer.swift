import SwiftUI
import UIKit

/// Turns a `ShareCardContent` into the shareable 1080x1080 PNG. `ImageRenderer` cannot wait on `AsyncImage`,
/// so the school logo is fetched first; any failure leaves `logo` nil and the card shows initials instead.
enum ShareCardRenderer {
  /// Logos come from a third-party host, so they skip our `X-Client-*` headers; the short timeout keeps a slow
  /// logo host from holding up the card.
  static let logoSession: URLSession = {
    let config = URLSessionConfiguration.ephemeral
    config.timeoutIntervalForRequest = 10
    return URLSession(configuration: config)
  }()

  static func loadLogo(_ urlString: String?, session: URLSession = logoSession) async -> UIImage? {
    guard let urlString, let url = URL(string: urlString), url.scheme == "https" || url.scheme == "http" else {
      return nil
    }
    guard let (data, response) = try? await session.data(from: url),
          (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true
    else { return nil }
    return UIImage(data: data)
  }

  private static func displayFont(_ size: CGFloat) -> UIFont {
    UIFont(name: "BarlowSemiCondensed-Bold", size: size) ?? .systemFont(ofSize: size, weight: .bold)
  }

  static func schoolLines(for name: String) -> ShareCardTextFit.Result {
    ShareCardTextFit.fit(name, maxWidth: ShareCardView.maxTextWidth, start: 100, min: 60) { text, size in
      (text as NSString).size(withAttributes: [.font: displayFont(size)]).width
    }
  }

  @MainActor
  static func render(_ content: ShareCardContent, logo: UIImage?) -> UIImage? {
    let card = ShareCardView(content: content, logo: logo, schoolLines: schoolLines(for: content.schoolName))
    let renderer = ImageRenderer(content: card)
    renderer.scale = 1
    renderer.isOpaque = true
    return renderer.uiImage
  }
}
