import Foundation
import Observation
import OSLog

private let viewModelLogger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "ProfileInbox")

/// State behind Player details > Inbox (web `ProfileInbox.vue` + `useProfileContacts.ts`).
@Observable
@MainActor
final class ProfileInboxViewModel {
  enum Filter: CaseIterable { case open, all }

  enum LoadState: Equatable {
    case loading
    case loaded
    case failed
  }

  static let loadFailedMessage = String(localized: "Failed to load your inbox. Please try again.")
  static let dismissFailedMessage = String(localized: "Couldn't dismiss this lead. Check your connection and try again.")

  private(set) var state: LoadState = .loading
  private(set) var leads: [ProfileLead] = []
  private(set) var counts: ProfileContactCounts = .zero
  var filter: Filter = .open
  /// Inline error under a lead whose Dismiss failed, keyed by lead id.
  private(set) var rowErrors: [String: String] = [:]
  private(set) var busyLeadIds: Set<String> = []

  let writeGate = WriteGate()
  private let service: any ProfileInboxServicing
  private var familyUnitId: String?
  /// Only the newest request may write: a slow answer for a family the parent switched away from must not land.
  private var latestFetch = 0

  init(service: any ProfileInboxServicing) {
    self.service = service
  }

  nonisolated deinit {}

  var visibleLeads: [ProfileLead] {
    switch filter {
    case .open: return leads.filter { $0.status != .dismissed }
    case .all: return leads
    }
  }

  /// Loads the family's inbox. A different family drops the old list first, so another athlete's leads never
  /// show while the new ones load; the same family keeps its list on screen until the answer replaces it.
  func load(familyUnitId newFamilyUnitId: String?, showsProgress: Bool = true) async {
    if newFamilyUnitId != familyUnitId {
      leads = []
      counts = .zero
      rowErrors = [:]
    }
    familyUnitId = newFamilyUnitId
    latestFetch += 1
    let fetchId = latestFetch
    guard let familyUnitId = FamilyUnitID.normalized(newFamilyUnitId) else {
      leads = []
      counts = .zero
      state = .failed
      return
    }
    if showsProgress || state == .failed { state = .loading }
    do {
      let inbox = try await service.fetchInbox(familyUnitId: familyUnitId)
      guard fetchId == latestFetch else { return }
      leads = inbox.leads
      counts = inbox.counts
      state = .loaded
    } catch {
      guard fetchId == latestFetch else { return }
      viewModelLogger.error("Inbox load failed: \(String(describing: error), privacy: .public)")
      leads = []
      counts = .zero
      state = .failed
    }
  }

  func retry() async {
    await load(familyUnitId: familyUnitId)
  }

  /// Dismisses a pending lead. The row stays pending until the server accepts, so a failure leaves it as it was.
  func dismiss(_ lead: ProfileLead) async {
    guard await !writeGate.blocksWrite() else { return }
    guard lead.status == .pending, let familyUnitId = FamilyUnitID.normalized(familyUnitId),
      !busyLeadIds.contains(lead.id)
    else { return }
    busyLeadIds.insert(lead.id)
    rowErrors[lead.id] = nil
    defer { busyLeadIds.remove(lead.id) }
    do {
      try await service.dismiss(leadId: lead.id, familyUnitId: familyUnitId)
    } catch {
      viewModelLogger.error("Dismiss failed: \(String(describing: error), privacy: .public)")
      rowErrors[lead.id] = (error as? ProfileInboxError)?.message ?? Self.dismissFailedMessage
      return
    }
    await load(familyUnitId: familyUnitId, showsProgress: false)
  }

  /// Called after the Assign sheet resolved a lead.
  func leadAssigned() async {
    await load(familyUnitId: familyUnitId, showsProgress: false)
  }
}
