import SwiftUI

/// Marks the coach the athlete saved as recruiting their area.
struct AreaCoachBadge: View {
  var body: some View {
    Text("Recruits my area")
      .font(.brand(.caption, weight: .medium))
      .padding(.horizontal, 10)
      .padding(.vertical, 4)
      .background(Color.successGreen.opacity(0.18), in: Capsule())
      .accessibilityIdentifier("areaCoachBadge")
  }
}

/// The saved page closest to a program's staff list.
struct StaffPageLink: Equatable {
  let url: URL
  let title: String

  init?(school: School?) {
    guard let school else { return nil }
    if let url = Self.webURL(school.athleticsUrl) {
      self.url = url
      title = String(localized: "\(school.name) athletics site")
    } else if let url = Self.webURL(school.website) {
      self.url = url
      title = String(localized: "\(school.name) website")
    } else {
      return nil
    }
  }

  /// Only web pages: a saved address can hold anything. One saved without "https://" gets it.
  private static func webURL(_ saved: String?) -> URL? {
    guard let text = saved?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
    let hasScheme = text.range(of: #"^[A-Za-z][A-Za-z0-9+.-]*:"#, options: .regularExpression) != nil
    guard let url = URL(string: hasScheme ? text : "https://\(text)"),
          ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil else { return nil }
    return url
  }
}
