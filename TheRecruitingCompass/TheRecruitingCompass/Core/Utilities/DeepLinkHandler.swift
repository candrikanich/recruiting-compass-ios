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

  private static let inviteTokenAllowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))

  private static func isValidInviteToken(_ token: String) -> Bool {
    !token.isEmpty && token.unicodeScalars.allSatisfy { inviteTokenAllowed.contains($0) }
  }

  private static let nextUpHost = "next-up"

  /// recruiting-compass://next-up/timeline
  static func url(for destination: NextUpDestination) -> URL {
    var components = URLComponents()
    components.scheme = scheme
    components.host = nextUpHost
    components.path = "/\(destination.rawValue)"
    guard let url = components.url else { preconditionFailure("Invalid Next up link: \(destination)") }
    return url
  }

  static func parse(_ url: URL) -> DeepLinkRoute {
    // Custom scheme: recruiting-compass://reset-password?token=...
    if url.scheme == scheme {
      if url.host == nextUpHost {
        return NextUpDestination(rawValue: String(url.path.dropFirst())).map(DeepLinkRoute.nextUp) ?? .unknown
      }
      guard url.host == "reset-password",
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            let token = components.queryItems?.first(where: { $0.name == "token" })?.value,
            isValidInviteToken(token) else {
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
       isValidInviteToken(token) {
      return .joinInvite(token: token)
    }

    // /guardian/claim/:token
    if url.path.hasPrefix("/guardian/claim/") {
      let token = url.path
        .replacing("/guardian/claim/", with: "")
        .trimmingCharacters(in: .whitespacesAndNewlines)
      if isValidInviteToken(token) {
        return .guardianClaim(token: token)
      }
    }

    return .unknown
  }
}
