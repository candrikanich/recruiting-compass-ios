import Foundation

/// What a new video link form opens with. Nothing is saved until the user taps Save.
struct VideoLinkDraft: Equatable {
  let platform: VideoLinkPlatform
  let url: String
  let title: String
}

extension VideoLinkPlatform {
  /// The platform a link's host belongs to, or `.other`.
  init(host: String?) {
    let host = host?.lowercased() ?? ""
    func isSite(_ domain: String) -> Bool { host == domain || host.hasSuffix(".\(domain)") }
    if isSite("hudl.com") {
      self = .hudl
    } else if isSite("youtube.com") || isSite("youtu.be") {
      self = .youtube
    } else if isSite("vimeo.com") {
      self = .vimeo
    } else {
      self = .other
    }
  }
}
