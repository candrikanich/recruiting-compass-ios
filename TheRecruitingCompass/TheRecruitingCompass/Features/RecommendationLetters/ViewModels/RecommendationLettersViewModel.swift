import Foundation
import Observation
import OSLog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "RecommendationLetters")

@Observable
@MainActor
final class RecommendationLettersViewModel {
  nonisolated deinit {}

  /// An open form. The owner is fixed when it opens, so switching athlete meanwhile can't move the letter.
  struct Form: Identifiable {
    let id = UUID()
    let letter: RecommendationLetter?
    let owner: RecommendationLetterPayload.Owner
  }

  private(set) var letters: [RecommendationLetter] = []
  private(set) var loadFailed = false
  private(set) var hasLoaded = false
  var statusFilter: LetterStatus?
  var deadlineFilter: LetterDeadline?
  var form: Form?
  var letterToDelete: RecommendationLetter?
  var deleteError: String?

  let writeGate = WriteGate()

  private let service: any RecommendationLettersManaging
  private let familyManager: FamilyManager
  private let authManager: any AuthManaging
  private var loadedFamilyId: String?

  init(
    service: (any RecommendationLettersManaging)? = nil,
    familyManager: FamilyManager? = nil,
    authManager: (any AuthManaging)? = nil
  ) {
    self.service = service ?? RecommendationLettersServiceImpl()
    self.familyManager = familyManager ?? .shared
    self.authManager = authManager ?? AuthManager.shared
  }

  /// A parent's new letter belongs to the athlete, who gets the reminders. nil until the family is known.
  var owner: RecommendationLetterPayload.Owner? {
    guard let familyUnitId = familyManager.familyUnitId,
          let userId = familyManager.selectedAthlete?.userId ?? authManager.user?.id
    else { return nil }
    return .init(userId: userId, familyUnitId: familyUnitId)
  }

  var showsSkeleton: Bool { !hasLoaded && !loadFailed }

  var isFiltering: Bool { statusFilter != nil || deadlineFilter != nil }

  var visibleLetters: [RecommendationLetter] {
    letters.filter { letter in
      (statusFilter == nil || letter.status == statusFilter)
        && (deadlineFilter == nil || letter.deadline() == deadlineFilter)
    }
  }

  func clearFilters() {
    statusFilter = nil
    deadlineFilter = nil
  }

  func load() async {
    guard let familyId = owner?.familyUnitId else { return }
    if loadedFamilyId != familyId {
      letters = []
      hasLoaded = false
      clearFilters()
    }
    loadedFamilyId = familyId
    loadFailed = false
    do {
      let fetched = try await service.fetchLetters(familyUnitId: familyId)
      guard loadedFamilyId == familyId else { return }
      letters = fetched.sorted(by: RecommendationLetter.newestFirst)
      hasLoaded = true
    } catch {
      // Leaving the screen cancels the load; that isn't a failure to report.
      guard loadedFamilyId == familyId, !Task.isCancelled else { return }
      logger.error("Couldn't load recommendation letters: \(error.localizedDescription)")
      loadFailed = true
    }
  }

  /// Pulling to refresh the error screen swaps in the skeleton, which cancels the pull's own task. The load has to
  /// outlive it, or the skeleton never goes away.
  func refresh() async { await Task { await load() }.value }

  func add() { openForm(for: nil) }

  func edit(_ letter: RecommendationLetter) { openForm(for: letter) }

  private func openForm(for letter: RecommendationLetter?) {
    guard let owner, !writeGate.blocksWrite() else { return }
    form = Form(letter: letter, owner: owner)
  }

  /// Returns what to tell the person when it couldn't save; nil when it did, which also closes the form.
  func save(_ draft: RecommendationLetterDraft, in form: Form) async -> String? {
    do {
      let saved: RecommendationLetter
      if let letter = form.letter {
        saved = try await service.updateLetter(id: letter.id, RecommendationLetterPayload(draft: draft))
      } else {
        saved = try await service.createLetter(RecommendationLetterPayload(draft: draft, owner: form.owner))
      }
      if form.owner.familyUnitId == loadedFamilyId {
        letters = (letters.filter { $0.id != saved.id } + [saved]).sorted(by: RecommendationLetter.newestFirst)
      }
      self.form = nil
      return nil
    } catch {
      logger.error("Couldn't save a recommendation letter: \(error.localizedDescription)")
      return await writeGate.explanation(for: error)
        ?? String(localized: "Couldn't save this letter. Check your connection and try again.")
    }
  }

  func requestDelete(_ letter: RecommendationLetter) {
    guard !writeGate.blocksWrite() else { return }
    letterToDelete = letter
  }

  func delete(_ letter: RecommendationLetter) async {
    do {
      try await service.deleteLetter(id: letter.id)
      letters.removeAll { $0.id == letter.id }
    } catch {
      logger.error("Couldn't delete a recommendation letter: \(error.localizedDescription)")
      deleteError = await writeGate.explanation(for: error)
        ?? String(localized: "Couldn't delete this letter. Check your connection and try again.")
    }
  }
}
