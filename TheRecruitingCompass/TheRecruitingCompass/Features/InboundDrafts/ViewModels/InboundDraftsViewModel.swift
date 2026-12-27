import Foundation
import Observation
import OSLog
import UIKit

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "InboundDraftsViewModel")

@Observable
@MainActor
final class InboundDraftsViewModel {

  nonisolated deinit {}

  var drafts: [InboundEmailDraft] = []
  var isLoading = false
  var errorMessage: String?

  /// Draft the review sheet is open for — presenting the Log Interaction form
  /// prefilled from it (#113) instead of blind-accepting the parsed fields.
  var draftToReview: InboundEmailDraft?
  /// Draft ids currently mid-discard, so the card can disable its buttons.
  var pendingActionDraftIds: Set<String> = []

  let writeGate = WriteGate()
  var showToast = false
  var toastMessage: String?
  private(set) var toastType: ToastType = .error

  private(set) var forwardingAddresses: [InboundFamilyAddress] = []

  private let apiService: any InboundDraftsAPIManaging
  private let authManager: any AuthManaging

  init(
    apiService: (any InboundDraftsAPIManaging)? = nil,
    authManager: (any AuthManaging)? = nil
  ) {
    self.apiService = apiService ?? InboundDraftsAPIService()
    self.authManager = authManager ?? AuthManager.shared
  }

  private var accessToken: String? { get async { await authManager.currentAccessToken() } }

  var currentUserId: String? { authManager.user?.id }

  var emptyMessage: String {
    forwardingAddresses.isEmpty
      ? String(localized: "Forward a coach's email to your family's forwarding address in Settings and it'll show up here.")
      : String(localized: "Forward a coach's email to the address above and it'll show up here.")
  }

  func load() async {
    async let drafts: Void = loadDrafts()
    async let addresses: Void = loadForwardingAddresses()
    _ = await (drafts, addresses)
  }

  /// Best-effort, as in Settings: without an address the screen still lists the drafts.
  private func loadForwardingAddresses() async {
    do {
      forwardingAddresses = try await apiService.fetchForwardingAddress(accessToken: accessToken)
    } catch {
      logger.error("fetchForwardingAddress failed: \(error.localizedDescription)")
    }
  }

  func copyForwardingAddress(_ address: String) {
    UIPasteboard.general.string = address
    presentToast(String(localized: "Address copied to clipboard"), type: .success)
  }

  func loadDrafts() async {
    isLoading = true
    errorMessage = nil
    defer { isLoading = false }

    do {
      drafts = try await apiService.fetchPendingDrafts(accessToken: accessToken)
    } catch {
      logger.error("loadDrafts failed: \(error.localizedDescription)")
      errorMessage = String(localized: "Failed to load drafts. Please try again.")
    }
  }

  /// Opens the Log Interaction form prefilled from this draft for review —
  /// "Confirm" no longer blind-accepts the parser's output (#113).
  func reviewDraft(_ draft: InboundEmailDraft) {
    guard !writeGate.blocksWrite() else { return }
    draftToReview = draft
  }

  /// Called once the review form successfully confirms the draft.
  func handleDraftConfirmed(_ id: String) {
    removeFromList(id)
  }

  func discard(_ draft: InboundEmailDraft) async {
    guard !pendingActionDraftIds.contains(draft.id) else { return }
    pendingActionDraftIds.insert(draft.id)
    defer { pendingActionDraftIds.remove(draft.id) }

    do {
      _ = try await apiService.discardDraft(id: draft.id, accessToken: accessToken)
      removeFromList(draft.id)
    } catch InboundDraftsAPIError.notFound {
      removeFromList(draft.id)
    } catch {
      logger.error("discard \(draft.id) failed: \(error.localizedDescription)")
      presentToast(String(localized: "Failed to discard this draft. Please try again."), type: .error)
    }
  }

  private func removeFromList(_ id: String) {
    drafts.removeAll { $0.id == id }
    if draftToReview?.id == id { draftToReview = nil }
  }

  private func presentToast(_ message: String, type: ToastType) {
    toastMessage = message
    toastType = type
    showToast = true
  }
}
