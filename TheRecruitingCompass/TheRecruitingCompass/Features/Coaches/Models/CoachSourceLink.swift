import Foundation

/// Where to find a school's coaches: its athletics site, or its main website when that is all there is. Web shows
/// the same line and link (`FindCoachesHint.vue`).
struct CoachSourceLink: Equatable {
  static let hint = String(localized: "Most programs list coaches on their athletics site.")

  let title: String
  let url: URL

  var accessibilityLabel: String { String(localized: "\(title), opens in your browser") }

  init?(school: School, lookedUpAthletics: String?) {
    if let athletics = Self.webAddress(school.athleticsUrl) ?? Self.webAddress(lookedUpAthletics) {
      title = String(localized: "\(school.name) athletics site")
      url = athletics
    } else if let website = Self.webAddress(school.website) {
      title = String(localized: "\(school.name) website")
      url = website
    } else {
      return nil
    }
  }

  /// Saved addresses are typed by people, so anything that isn't a plain http(s) address is no link at all.
  static func webAddress(_ raw: String?) -> URL? {
    guard let raw, let url = URL(string: raw), let scheme = url.scheme?.lowercased(),
          scheme == "http" || scheme == "https", url.host?.isEmpty == false else { return nil }
    return url
  }
}

extension School {
  /// `city`, else the "City, ST" prefix of `location`, which is all web saves.
  var lookupCity: String? {
    [city, location?.split(separator: ",").first.map(String.init)]
      .compactMap { $0?.trimmingCharacters(in: .whitespaces) }
      .first { !$0.isEmpty }
  }
}
