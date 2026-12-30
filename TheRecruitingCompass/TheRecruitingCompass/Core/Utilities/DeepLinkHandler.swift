import Foundation

enum DeepLinkHandler {
  static let scheme = "recruiting-compass"
  static let universalLinkHosts: Set<String> = {
    var hosts: Set<String> = [
      "therecruitingcompass.com",
      "www.therecruitingcompass.com",
      "myrecruitingcompass.com",
      "www.myrecruitingcompass.com"
    ]
    #if DEBUG
    hosts.insert("localhost")
    hosts.insert("127.0.0.1")
    #endif
    return hosts
  }()

  private static let tokenAllowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))

  private static func isValidToken(_ token: String) -> Bool {
    !token.isEmpty && token.unicodeScalars.allSatisfy { tokenAllowed.contains($0) }
  }

  private static let nextUpHost = "next-up"

  /// Part of links the widget has already saved, which can still be tapped after an update: don't rename them.
  private static let nextUpPaths: [String: NextUpDestination] = [
    "add-school": .addSchool, "add-coach": .addCoach(schoolId: nil), "coaches": .coaches, "settings": .settings, "timeline": .timeline,
    "events": .events, "log-interaction": .logInteraction, "video-links": .videoLinks, "metrics": .metrics
  ]

  /// recruiting-compass://next-up/timeline, or recruiting-compass://next-up/timeline?task=<id> for one task.
  /// recruiting-compass://next-up/add-coach?school=<id> opens the form on that school.
  static func url(for destination: NextUpDestination) -> URL {
    var components = URLComponents()
    components.scheme = scheme
    components.host = nextUpHost
    var screen = destination
    switch destination {
    case .task(let id):
      screen = .timeline
      components.queryItems = [URLQueryItem(name: "task", value: id)]
    case .addCoach(let schoolId?):
      screen = .addCoach(schoolId: nil)
      components.queryItems = [URLQueryItem(name: "school", value: schoolId)]
    default: break
    }
    guard let name = nextUpPaths.first(where: { $0.value == screen })?.key else {
      preconditionFailure("No Next up link for \(destination)")
    }
    components.path = "/\(name)"
    guard let url = components.url else { preconditionFailure("Invalid Next up link: \(destination)") }
    return url
  }

  private static func parseNextUp(_ url: URL) -> DeepLinkRoute {
    guard let screen = nextUpPaths[String(url.path.dropFirst())] else { return .unknown }
    func id(_ name: String) -> String? {
      URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?
        .first { $0.name == name }?.value.flatMap { isValidToken($0) ? $0 : nil }
    }
    switch screen {
    case .timeline: return .nextUp(id("task").map { .task(id: $0) } ?? screen)
    case .addCoach: return .nextUp(.addCoach(schoolId: id("school")))
    default: return .nextUp(screen)
    }
  }

  static func parse(_ url: URL) -> DeepLinkRoute {
    // Custom scheme: recruiting-compass://reset-password?token=...
    if url.scheme == scheme {
      if url.host == nextUpHost {
        return parseNextUp(url)
      }
      guard url.host == "reset-password",
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            let token = components.queryItems?.first(where: { $0.name == "token" })?.value,
            isValidToken(token) else {
        return .unknown
      }
      return .resetPassword(token: token)
    }

    // Universal links: https://myrecruitingcompass.com/join?token=...
    guard url.scheme == "http" || url.scheme == "https",
          let host = url.host,
          universalLinkHosts.contains(host) else {
      return .unknown
    }

    // /join?token=...
    if url.path == "/join",
       let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
       let token = components.queryItems?.first(where: { $0.name == "token" })?.value,
       isValidToken(token) {
      return .joinInvite(token: token)
    }

    // /guardian/claim/:token
    if url.path.hasPrefix("/guardian/claim/") {
      let token = url.path
        .replacing("/guardian/claim/", with: "")
        .trimmingCharacters(in: .whitespacesAndNewlines)
      if isValidToken(token) {
        return .guardianClaim(token: token)
      }
    }

    return .unknown
  }
}
