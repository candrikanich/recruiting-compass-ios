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
    /// Another family's plan. The Plan screen only knows the family the app is showing, so it isn't offered here.
    case readOnlyPlan(athleteName: String)
    case chooseAthlete([AthleteRecipient])
    case videoLinksFull(limit: Int)
    case fileMissing
    case video(VideoLinksEditorViewModel, VideoLinkDraft)
    case document(DocumentsListViewModel)
  }

  let item: SharedItem
  private(set) var step: Step = .loading
  private var chosen: AthleteRecipient?
  /// The plan of the family being saved to, when the app is showing a different one.
  private(set) var otherFamilyPlan: EntitlementStore?

  private let inbox: SharedItemsInbox
  private let familyManager: FamilyManager
  private let authManager: any AuthManaging
  private let videoLinksService: any VideoLinksManaging
  private let documentsService: (any DocumentsManaging)?
  private let schoolsService: (any SchoolsManaging)?
  private let entitlementService: any EntitlementManaging

  nonisolated deinit {}

  init(
    item: SharedItem,
    inbox: SharedItemsInbox,
    familyManager: FamilyManager? = nil,
    authManager: (any AuthManaging)? = nil,
    videoLinksService: any VideoLinksManaging = VideoLinksServiceImpl(),
    documentsService: (any DocumentsManaging)? = nil,
    schoolsService: (any SchoolsManaging)? = nil,
    entitlementService: any EntitlementManaging = EntitlementServiceImpl(supabaseManager: .shared)
  ) {
    self.item = item
    self.inbox = inbox
    self.familyManager = familyManager ?? .shared
    self.authManager = authManager ?? AuthManager.shared
    self.videoLinksService = videoLinksService
    self.documentsService = documentsService
    self.schoolsService = schoolsService
    self.entitlementService = entitlementService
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
    step = .loading
    let plan = await plan(for: recipient)
    // A later tap chose someone else: only that one may open a form.
    guard chosen == recipient else { return }
    otherFamilyPlan = plan
    if let plan, plan.isReadOnly {
      step = .readOnlyPlan(athleteName: recipient.name)
      return
    }
    switch item.kind {
    case .video: await openVideoForm(for: recipient)
    case .document: await openDocumentForm(for: recipient)
    case .event: step = .failed
    }
  }

  func saved() {
    inbox.removeSaved(item)
  }

  /// Nil for the family the app is showing, whose plan the app already tracks.
  private func plan(for recipient: AthleteRecipient) async -> EntitlementStore? {
    guard recipient.familyUnitId != familyManager.familyUnitId else { return nil }
    let store = EntitlementStore(service: entitlementService)
    await store.load(familyUnitId: recipient.familyUnitId)
    return store
  }

  private func openVideoForm(for recipient: AthleteRecipient) async {
    let editor = VideoLinksEditorViewModel(
      service: videoLinksService, athleteUserId: recipient.userId,
      familyUnitId: recipient.familyUnitId, isReadOnly: false)
    // The limit and the new link's position both come from the links already there.
    await editor.load()
    guard chosen == recipient else { return }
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
    // Doesn't depend on this review still being open: the upload can outlast the form.
    documents.onUploaded = { [inbox, item] in inbox.removeSaved(item) }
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
