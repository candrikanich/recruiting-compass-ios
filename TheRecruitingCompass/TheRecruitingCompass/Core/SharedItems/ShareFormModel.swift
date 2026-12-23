import Foundation
import Observation
import OSLog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "ShareExtension")

/// The share sheet's form. It lives with the app's code so the app's tests can reach it; only the extension shows it.
@Observable
@MainActor
final class ShareFormModel {
  enum Stage: Equatable {
    case loading
    case ready
    case blocked(Blocker)
  }

  enum Blocker: Equatable {
    case signedOut, switchedOff, unreadable, tooLarge, pdfInSafari
  }

  private(set) var stage: Stage = .loading
  var kind: SharedItem.Kind = .event
  private(set) var kinds: [SharedItem.Kind] = []
  var title = ""
  private(set) var errorText: String?

  private let store: SharedItemStore
  private var content: SharedContent?

  init(store: SharedItemStore = .shared) {
    self.store = store
  }

  nonisolated deinit {}

  func received(_ content: SharedContent?) {
    if let blocker = blocker(for: content) {
      stage = .blocked(blocker)
      return
    }
    guard let content else { return }
    self.content = content
    kinds = content.kinds
    kind = content.kinds[0]
    title = content.title
    stage = .ready
  }

  /// False when nothing was saved; the form then says why.
  func save() -> Bool {
    guard let content else { return false }
    errorText = nil
    let typed = title.trimmingCharacters(in: .whitespacesAndNewlines)
    let title = typed.isEmpty ? content.title : typed
    do {
      switch content {
      case .link(let url, _, let page):
        // Only the event form reads the page, so nothing else keeps a copy of it.
        try store.add(kind: kind, title: title, url: url, page: kind == .event ? page : nil)
      case .pdf(let file):
        try store.add(kind: .document, title: title, file: file)
      case .pdfInSafari:
        return false
      }
      return true
    } catch SharedItemStore.StoreError.signedOut {
      stage = .blocked(.signedOut)
    } catch {
      logger.error("Couldn't save a shared item: \(error.localizedDescription)")
      errorText = String(localized: "That didn't save. Check that your device has free space, then try again.")
    }
    return false
  }

  /// The upload limit in Documents. Refused here, so nobody finds out at review.
  private static let maxFileBytes = 100 * 1024 * 1024

  private func blocker(for content: SharedContent?) -> Blocker? {
    guard store.acceptsItems else { return .switchedOff }
    guard store.ownerId != nil else { return .signedOut }
    switch content {
    case nil: return .unreadable
    case .link: return nil
    case .pdfInSafari: return .pdfInSafari
    case .pdf(let file):
      guard let size = try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int else { return .unreadable }
      return size > Self.maxFileBytes ? .tooLarge : nil
    }
  }
}
