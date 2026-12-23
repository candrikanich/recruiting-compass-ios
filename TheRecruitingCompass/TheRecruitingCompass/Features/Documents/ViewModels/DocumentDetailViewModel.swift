import Foundation
import Observation
import OSLog

private let logger = Logger(
  subsystem: "com.chrisandrikanich.TheRecruitingCompass",
  category: "DocumentDetailViewModel"
)

@Observable
@MainActor
final class DocumentDetailViewModel {

  nonisolated deinit {}

  // MARK: - State

  var document: Document?
  var versions: [DocumentVersion] = []
  var schools: [School] = []
  var isLoading = false
  var errorMessage: String?

  /// Drives the error alert directly, without a view-local Binding(get:set:) wrapper.
  /// Only shows once a document has loaded — a load failure has its own not-found/error UI.
  var isShowingErrorAlert: Bool {
    get { errorMessage != nil && document != nil && !showEditSheet && !showShareModal }
    set { if !newValue { clearError() } }
  }
  var isNotFound = false
  let writeGate = WriteGate()
  var shouldDismiss = false

  // MARK: - Edit State

  var showEditSheet = false
  var editTitle = ""
  var editDescription = ""
  var editSchoolId: String?
  var isSaving = false

  // MARK: - Share State

  var showShareModal = false
  var selectedSchoolIds: Set<String> = []

  // MARK: - Version State

  var isUploadingNewVersion = false
  var uploadProgress: Double = 0
  var showRestoreConfirmation = false
  var versionToRestore: DocumentVersion?

  // MARK: - Delete State

  var showDeleteConfirmation = false
  var isDeleting = false

  // MARK: - Dependencies

  private let documentsService: any DocumentsManaging
  private let schoolsService: any SchoolsManaging
  private let authManager: any AuthManaging
  private let familyManager: FamilyManager
  private let cache: (any CacheManaging)?

  private static let documentCacheTTL: TimeInterval = 60

  let documentId: String

  // MARK: - Computed

  /// The user whose document we read/write. When a parent is viewing an
  /// athlete, documents belong to the athlete (mirrors web +
  /// OffersListViewModel); otherwise the logged-in user's own id.
  private var userId: String? {
    familyManager.selectedAthlete?.userId ?? authManager.user?.id
  }

  func schoolName(for schoolId: String?) -> String {
    guard let id = schoolId else { return String(localized: "General") }
    return schools.first { $0.id == id }?.name ?? String(localized: "Unknown")
  }

  var availableSchoolsForShare: [School] {
    let sharedIds = Set(document?.sharedWithSchools ?? [])
    return schools.filter { !sharedIds.contains($0.id) }
  }

  var canSaveEdit: Bool {
    let title = editTitle.trimmingCharacters(in: .whitespaces)
    return !title.isEmpty && title.count <= 100 && (editDescription.count <= 500)
  }

  // MARK: - Init

  init(
    documentId: String,
    documentsService: (any DocumentsManaging)? = nil,
    schoolsService: (any SchoolsManaging)? = nil,
    authManager: (any AuthManaging)? = nil,
    familyManager: FamilyManager? = nil,
    cache: (any CacheManaging)? = nil
  ) {
    self.documentId = documentId
    self.documentsService = documentsService ?? DocumentsServiceImpl()
    self.schoolsService = schoolsService ?? SchoolsServiceImpl(supabaseManager: .shared)
    self.authManager = authManager ?? AuthManager.shared
    self.familyManager = familyManager ?? FamilyManager.shared
    self.cache = cache
  }

  // MARK: - Load

  func loadDocument() async {
    guard authManager.user != nil else {
      errorMessage = "You must be signed in to view this document."
      return
    }

    logger.debug("Loading document: \(self.documentId)")
    isLoading = true
    errorMessage = nil
    isNotFound = false
    defer { isLoading = false }

    let cacheKey = "document:\(documentId)"
    let cacheToUse = cache ?? InMemoryCache.shared

    if let cachedDoc = await cacheToUse.get(Document.self, forKey: cacheKey) {
      document = cachedDoc
      logger.info("Loaded document from cache: \(self.documentId)")
      await fetchVersions()
      return
    }

    do {
      document = try await documentsService.fetchDocument(id: self.documentId)
      if let doc = document {
        await cacheToUse.set(doc, forKey: cacheKey, ttlSeconds: Self.documentCacheTTL)
      }
      logger.info("Loaded document: \(self.documentId)")
      await fetchVersions()
    } catch {
      logger.error("Failed to load document: \(error.localizedDescription)")
      if Self.isDocumentNotFound(error) {
        document = nil
        isNotFound = true
        self.errorMessage = nil
      } else if Self.isUnauthorized(error) {
        await handleAuthErrorIfNeeded(error)
      } else {
        self.errorMessage = "Unable to load document details. Check your connection."
      }
    }
  }

  private static func isDocumentNotFound(_ error: Error) -> Bool {
    let ns = error as NSError
    if ns.code == 404 { return true }
    let msg = error.localizedDescription.lowercased()
    return msg.contains("not found") || msg.contains("404") || msg.contains("pgrst116")
  }

  private static func isUnauthorized(_ error: Error) -> Bool {
    let ns = error as NSError
    if ns.code == 401 { return true }
    let msg = error.localizedDescription.lowercased()
    return msg.contains("401") || msg.contains("unauthorized") || msg.contains("jwt") || msg.contains("session expired")
  }

  private func handleAuthErrorIfNeeded(_ error: Error) async {
    guard Self.isUnauthorized(error) else { return }
    logger.warning("Unauthorized error - signing out")
    do {
      try await authManager.logout()
    } catch {
      logger.error("Logout failed: \(error.localizedDescription)")
    }
    self.errorMessage = "Your session has expired. Please sign in again."
  }

  func loadSchools() async {
    guard let familyUnitId = familyManager.familyUnitId else { return }

    do {
      schools = try await schoolsService.fetchSchools(familyUnitId: familyUnitId)
    } catch {
      // intentionally silent: schools only back the share sheet's picker; a
      // failure here shouldn't overwrite the document detail's own error state.
      // The picker simply shows no schools, which is self-evident in its UI.
      logger.error("Failed to load schools: \(error.localizedDescription)")
    }
  }

  /// Invalidates this document's cache, plus DocumentsListViewModel's cached
  /// list (Phase 3.6) so an edit/share/delete shows correctly on next visit
  /// to the list screen. Call after any mutation.
  private func invalidateDocumentCache() async {
    let cacheToUse = cache ?? InMemoryCache.shared
    await cacheToUse.remove(forKey: "document:\(documentId)")
    if let familyUnitId = familyManager.resolvedFamilyUnitId {
      await cacheToUse.remove(forKey: ListCacheKeys.documents(familyUnitId: familyUnitId))
    }
  }

  // MARK: - Edit

  func openEditForm() {
    guard !writeGate.blocksWrite() else { return }
    guard let doc = document else { return }
    editTitle = doc.title
    editDescription = doc.description ?? ""
    editSchoolId = doc.schoolId
    showEditSheet = true
  }

  func saveEdit() async {
    guard canSaveEdit else { return }
    isSaving = true
    defer { isSaving = false }

    let title = editTitle.trimmingCharacters(in: .whitespaces)
    let desc = editDescription.trimmingCharacters(in: .whitespaces)
    let descOpt = desc.isEmpty ? nil : desc

    do {
      document = try await documentsService.updateDocument(
        id: self.documentId,
        title: title,
        description: descOpt,
        schoolId: editSchoolId
      )
      await invalidateDocumentCache()
      showEditSheet = false
      logger.info("Updated document: \(self.documentId)")
    } catch {
      logger.error("Failed to save: \(error.localizedDescription)")
      if Self.isUnauthorized(error) {
        await handleAuthErrorIfNeeded(error)
      } else {
        self.errorMessage = await writeGate.explanation(for: error) ?? "Failed to save changes. Please try again."
      }
    }
  }

  // MARK: - Share

  func presentShareModal() {
    guard !writeGate.blocksWrite() else { return }
    selectedSchoolIds = []
    showShareModal = true
  }

  func toggleSchoolSelection(_ schoolId: String) {
    if selectedSchoolIds.contains(schoolId) {
      selectedSchoolIds.remove(schoolId)
    } else {
      selectedSchoolIds.insert(schoolId)
    }
  }

  func saveShare() async {
    guard document != nil else { return }

    for schoolId in selectedSchoolIds {
      do {
        try await documentsService.shareDocument(documentId: self.documentId, schoolId: schoolId)
      } catch {
        logger.error("Failed to share: \(error.localizedDescription)")
        if Self.isUnauthorized(error) {
          await handleAuthErrorIfNeeded(error)
        } else {
          self.errorMessage = await writeGate.explanation(for: error) ?? "Failed to share document. Check your connection."
        }
        return
      }
    }

    selectedSchoolIds = []
    showShareModal = false
    if let refreshed = try? await documentsService.fetchDocument(id: self.documentId) {
      document = refreshed
    }
    await invalidateDocumentCache()
    logger.info("Saved share for document: \(self.documentId)")
  }

  func removeShare(schoolId: String) async {
    // Tapped inside the share sheet, which would hide the notice behind it.
    guard await !writeGate.isStillReadOnly() else {
      errorMessage = writeGate.noticeMessage
      return
    }
    do {
      try await documentsService.revokeShare(documentId: self.documentId, schoolId: schoolId)
      if let refreshed = try? await documentsService.fetchDocument(id: self.documentId) {
        document = refreshed
      }
      await invalidateDocumentCache()
      logger.info("Removed share for document: \(self.documentId)")
    } catch {
      logger.error("Failed to remove share: \(error.localizedDescription)")
      if Self.isUnauthorized(error) {
        await handleAuthErrorIfNeeded(error)
      } else {
        self.errorMessage = await writeGate.explanation(for: error) ?? "Failed to remove school access."
      }
    }
  }

  // MARK: - Version History

  func fetchVersions() async {
    guard let doc = document else { return }

    do {
      versions = try await documentsService.fetchVersionHistory(documentId: self.documentId, document: doc)
    } catch {
      // intentionally silent: version history is a secondary detail section;
      // the document itself loaded fine, and an empty list here reads as
      // "no other versions" rather than an error worth interrupting the user for.
      logger.error("Failed to fetch versions: \(error.localizedDescription)")
      versions = []
    }
  }

  func confirmRestore(version: DocumentVersion) {
    guard !writeGate.blocksWrite() else { return }
    versionToRestore = version
    showRestoreConfirmation = true
  }

  func restoreVersion() async {
    guard await !writeGate.blocksWrite() else { return }
    guard let version = versionToRestore, document != nil else {
      showRestoreConfirmation = false
      versionToRestore = nil
      return
    }

    showRestoreConfirmation = false
    versionToRestore = nil

    let currentVersionId = versions.first { $0.isCurrent }?.id
    if let currentId = currentVersionId {
      do {
        try await documentsService.updateDocumentIsCurrent(id: currentId, isCurrent: false)
      } catch {
        logger.error("Failed to unmark current: \(error.localizedDescription)")
        if Self.isUnauthorized(error) {
          await handleAuthErrorIfNeeded(error)
        } else {
          self.errorMessage = await writeGate.explanation(for: error) ?? "Failed to restore version. Please try again."
        }
        return
      }
    }

    do {
      try await documentsService.updateDocumentIsCurrent(id: version.id, isCurrent: true)
      if let refreshed = try? await documentsService.fetchDocument(id: self.documentId) {
        document = refreshed
      }
      await invalidateDocumentCache()
      await fetchVersions()
      logger.info("Restored version \(version.version)")
    } catch {
      logger.error("Failed to restore: \(error.localizedDescription)")
      if Self.isUnauthorized(error) {
        await handleAuthErrorIfNeeded(error)
      } else {
        self.errorMessage = await writeGate.explanation(for: error) ?? "Failed to restore version. Please try again."
      }
    }
  }

  func uploadNewVersion(file: URL) async {
    guard let userId, let uploaderId = authManager.user?.id, let doc = document else { return }

    let ext = "." + file.pathExtension.lowercased()
    guard doc.type.allowedExtensions.contains(ext) else {
      errorMessage = "Invalid file type. \(doc.type.label) requires \(doc.type.allowedExtensions.joined(separator: ", "))."
      return
    }

    let maxBytes = 100 * 1024 * 1024
    if let fileSize = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, fileSize > maxBytes {
      errorMessage = "File exceeds 100MB limit."
      return
    }

    guard let familyUnitId = familyManager.resolvedFamilyUnitId else {
      errorMessage = FamilyUnitID.MissingError.missing.errorDescription
      return
    }

    isUploadingNewVersion = true
    uploadProgress = 0
    defer {
      isUploadingNewVersion = false
      uploadProgress = 0
    }

    do {
      let data = try Data(contentsOf: file)
      let mimeType = mimeTypeForExtension(file.pathExtension)
      let newVersion = (versions.map { $0.version }.max() ?? doc.version) + 1

      uploadProgress = 0.5
      let newDoc = try await documentsService.uploadDocument(
        userId: userId,
        uploadedBy: uploaderId,
        file: data,
        fileName: file.lastPathComponent,
        mimeType: mimeType,
        type: doc.type,
        title: doc.title,
        description: doc.description,
        schoolId: doc.schoolId,
        version: newVersion,
        familyUnitId: familyUnitId
      )
      uploadProgress = 1
      document = newDoc
      await invalidateDocumentCache()
      await fetchVersions()
      logger.info("Uploaded new version for document: \(self.documentId)")
    } catch {
      logger.error("Upload failed: \(error.localizedDescription)")
      if Self.isUnauthorized(error) {
        await handleAuthErrorIfNeeded(error)
      } else {
        self.errorMessage = await writeGate.explanation(for: error)
          ?? "Upload failed. Please check your connection and try again."
      }
    }
  }

  private func mimeTypeForExtension(_ ext: String) -> String {
    switch ext.lowercased() {
    case "pdf": return "application/pdf"
    case "mp4": return "video/mp4"
    case "mov": return "video/quicktime"
    case "avi": return "video/x-msvideo"
    case "txt": return "text/plain"
    case "doc": return "application/msword"
    case "docx": return "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
    case "csv": return "text/csv"
    case "xls": return "application/vnd.ms-excel"
    case "xlsx": return "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
    default: return "application/octet-stream"
    }
  }

  // MARK: - Delete

  func confirmDelete() {
    guard !writeGate.blocksWrite() else { return }
    showDeleteConfirmation = true
  }

  func deleteDocument() async {
    guard await !writeGate.blocksWrite() else { return }
    guard let userId else { return }
    let idToDelete = document?.id ?? self.documentId

    isDeleting = true
    defer { isDeleting = false }

    do {
      try await documentsService.deleteDocument(id: idToDelete, userId: userId)
      await invalidateDocumentCache()
      shouldDismiss = true
      logger.info("Deleted document: \(self.documentId)")
    } catch {
      logger.error("Delete failed: \(error.localizedDescription)")
      if Self.isUnauthorized(error) {
        await handleAuthErrorIfNeeded(error)
      } else {
        self.errorMessage = await writeGate.explanation(for: error) ?? "Failed to delete document. Please try again."
      }
    }
  }

  // MARK: - Retry

  func clearError() {
    errorMessage = nil
  }

}
