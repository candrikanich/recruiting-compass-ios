import Foundation
import Observation
import OSLog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "SharedItems")

/// Takes one shared item to the form that saves it. The item leaves the list only once that form has saved.
@Observable
@MainActor
final class SharedItemReviewViewModel: Identifiable {
  enum Step {
    case loading
    case failed
    case noAthlete
    case chooseAthlete([AthleteRecipient])
    case videoLinksFull(limit: Int)
    case fileMissing
    case video(VideoLinksEditorViewModel, VideoLinkDraft)
    case document(DocumentsListViewModel)
  }

  let item: SharedItem
  private(set) var step: Step = .loading
  private var chosen: AthleteRecipient?

  private let inbox: SharedItemsInbox
  private let familyManager: FamilyManager
  private let authManager: any AuthManaging
  private let videoLinksService: any VideoLinksManaging
  private let documentsService: (any DocumentsManaging)?
  private let schoolsService: (any SchoolsManaging)?

  nonisolated deinit {}

  init(
    item: SharedItem,
    inbox: SharedItemsInbox,
    familyManager: FamilyManager? = nil,
    authManager: (any AuthManaging)? = nil,
    videoLinksService: any VideoLinksManaging = VideoLinksServiceImpl(),
    documentsService: (any DocumentsManaging)? = nil,
    schoolsService: (any SchoolsManaging)? = nil
  ) {
    self.item = item
    self.inbox = inbox
    self.familyManager = familyManager ?? .shared
    self.authManager = authManager ?? AuthManager.shared
    self.videoLinksService = videoLinksService
    self.documentsService = documentsService
    self.schoolsService = schoolsService
  }

  /// Who it will be saved for, or nil when that is the signed-in user.
  var athleteName: String? {
    guard let chosen, chosen.userId != authManager.user?.id else { return nil }
    return chosen.name
  }

  /// Also the retry: it goes straight back to an athlete already chosen.
  func start() async {
    if let chosen { return await choose(chosen) }
    step = .loading
    do {
      let recipients = try await familyManager.athleteRecipients()
      switch recipients.count {
      case 0: step = .noAthlete
      case 1: await choose(recipients[0])
      default: step = .chooseAthlete(recipients)
      }
    } catch {
      logger.error("Couldn't load athletes for a shared item: \(error.localizedDescription)")
      step = .failed
    }
  }

  func choose(_ recipient: AthleteRecipient) async {
    chosen = recipient
    switch item.kind {
    case .video: await openVideoForm(for: recipient)
    case .document: await openDocumentForm(for: recipient)
    case .event: step = .failed
    }
  }

  func saved() {
    inbox.removeSaved(item)
  }

  private func openVideoForm(for recipient: AthleteRecipient) async {
    step = .loading
    let editor = VideoLinksEditorViewModel(
      service: videoLinksService, athleteUserId: recipient.userId,
      familyUnitId: recipient.familyUnitId, isReadOnly: false)
    // The limit and the new link's position both come from the links already there.
    await editor.load()
    if editor.errorMessage != nil {
      step = .failed
    } else if !editor.canAddLink {
      step = .videoLinksFull(limit: editor.maxLinks)
    } else {
      step = .video(editor, VideoLinkDraft(item: item))
    }
  }

  private func openDocumentForm(for recipient: AthleteRecipient) async {
    guard let file = inbox.fileURL(for: item) else {
      step = .fileMissing
      return
    }
    let documents = DocumentsListViewModel(
      documentsService: documentsService, schoolsService: schoolsService, authManager: authManager,
      familyManager: familyManager, recipient: recipient)
    // Held by the upload itself, so the item is removed even if the form closes before the upload finishes.
    documents.onUploaded = { [self] in saved() }
    documents.presentUploadForm(title: item.title, file: file)
    step = .document(documents)
    await documents.loadSchools()
  }
}

extension VideoLinkDraft {
  init(item: SharedItem) {
    self.init(
      platform: VideoLinkPlatform(host: item.url?.host()), url: item.url?.absoluteString ?? "", title: item.title)
  }
}
