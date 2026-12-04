import Foundation
import Observation
import OSLog
import SwiftUI
import UniformTypeIdentifiers

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "ShareCard")

@Observable
@MainActor
final class ShareCardViewModel: Identifiable {
  nonisolated deinit {}

  enum Phase: Equatable {
    case loading
    case ready
    case failed
  }

  enum SaveState: Equatable {
    case idle
    case saving
    case saved
    case denied
    case failed
  }

  private(set) var phase: Phase = .loading
  private(set) var image: UIImage?
  private(set) var content: ShareCardContent
  private(set) var saveState: SaveState = .idle

  let kind: ShareCardKind
  private let logoUrl: String?
  private let athleteUserId: String?
  private let preferenceService: any PreferenceManaging
  private let loadLogo: (String?) async -> UIImage?
  private let savePhoto: (UIImage) async -> ShareCardPhotoSaver.Outcome
  private let loadUserGraduationYear: (String) async -> Int?

  init(
    kind: ShareCardKind,
    schoolName: String,
    logoUrl: String?,
    athleteName: String,
    athleteUserId: String?,
    preferenceService: any PreferenceManaging,
    loadLogo: @escaping (String?) async -> UIImage? = { await ShareCardRenderer.loadLogo($0) },
    savePhoto: @escaping (UIImage) async -> ShareCardPhotoSaver.Outcome = { await ShareCardPhotoSaver.save($0) },
    loadUserGraduationYear: @escaping (String) async -> Int? = { await ShareCardGraduationYear.fetch(userId: $0) }
  ) {
    self.kind = kind
    self.logoUrl = logoUrl
    self.athleteUserId = athleteUserId
    self.preferenceService = preferenceService
    self.loadLogo = loadLogo
    self.savePhoto = savePhoto
    self.loadUserGraduationYear = loadUserGraduationYear
    self.content = ShareCardContent(
      kind: kind, schoolName: schoolName, athleteName: athleteName, sport: nil, graduationYear: nil)
  }

  /// Sport and class year are best-effort: a failed read leaves them off the card rather than blocking the share.
  func load() async {
    phase = .loading
    var details: PlayerDetails?
    var graduationYear: Int?
    if let athleteUserId {
      do {
        details = try await preferenceService.fetchPreferences(category: .player, userId: athleteUserId)
      } catch {
        logger.debug("Share card could not read player details: \(error.localizedDescription)")
      }
      // Same order as web: player details first, then the athlete's own `users` row (never the signed-in parent's).
      graduationYear = details?.graduationYear
      if graduationYear == nil { graduationYear = await loadUserGraduationYear(athleteUserId) }
    }
    content = ShareCardContent(
      kind: kind, schoolName: content.schoolName, athleteName: content.athleteName,
      sport: details?.primarySport, graduationYear: graduationYear)
    let logo = await loadLogo(logoUrl)
    image = ShareCardRenderer.render(content, logo: logo)
    phase = image == nil ? .failed : .ready
  }

  /// A system share sheet doesn't report whether the user finished, so this fires when sharing is started.
  func trackShareStarted() {
    ShareCardAnalytics.generated(kind: kind, action: .share)
  }

  func saveToPhotos() async {
    guard let image, saveState != .saving else { return }
    saveState = .saving
    let outcome = await savePhoto(image)
    switch outcome {
    case .saved:
      saveState = .saved
      ShareCardAnalytics.generated(kind: kind, action: .download)
    case .denied:
      saveState = .denied
    case .failed:
      saveState = .failed
    }
  }

  var saveMessage: String? {
    switch saveState {
    case .saved: return "Saved to your photos"
    case .denied: return "Photos access is off. Turn it on in Settings to save the card."
    case .failed: return "Couldn't save the card. Try again in a moment."
    case .idle, .saving: return nil
    }
  }
}

/// PNG bytes for `ShareLink`, so the recipient gets a lossless 1080x1080 file rather than a re-encoded JPEG.
struct ShareCardPNG: Transferable {
  let image: UIImage

  static var transferRepresentation: some TransferRepresentation {
    DataRepresentation(exportedContentType: .png) { card in
      guard let data = card.image.pngData() else { throw CocoaError(.fileWriteUnknown) }
      return data
    }
  }
}
