import Foundation
import Helpers
import OSLog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "AccountProvisioning")

/// iOS's analogue to web's `ensureAccountProvisioned()` — called on every authenticated
/// session (explicit login, and the email-confirmation transition) to flush signup-time
/// `pending_*` auth metadata into real preferences. See
/// `planning/iOS_SPEC_preconfirm-onboarding-step1-2026-09-11.md`.
protocol AccountProvisioning: Sendable {
  func flushPendingOnboardingStep1(for userId: String) async
}

final class AccountProvisioningService: AccountProvisioning {
  private let supabaseManager: any SupabaseManaging
  private let preferenceService: any PreferenceManaging

  init(supabaseManager: any SupabaseManaging, preferenceService: any PreferenceManaging) {
    self.supabaseManager = supabaseManager
    self.preferenceService = preferenceService
  }

  /// Never throws out of the auth flow — sign-in/confirmation must succeed regardless of
  /// whether this flush succeeds. Idempotent: writes nothing once the player has a primary sport /
  /// graduation year, respectively, and a home location has been saved. Sport and grad year flush independently — a parent-invite
  /// signup may only carry one of the two (unlike self-signup step 1, which always collects
  /// both together), and dropping the one it does have re-prompts the player for it.
  /// Every read and write names `userId`, and the session is checked against it before each write. Stopping early
  /// leaves the answers pending for that account's next sign-in.
  func flushPendingOnboardingStep1(for userId: String) async {
    do {
      // Checked after the read: the metadata is that of whoever is signed in now.
      guard let metadata = await supabaseManager.currentUserMetadata(), await isSignedIn(userId) else { return }
      let pendingSport = Self.stringValue(metadata["pending_primary_sport"]).flatMap { $0.isEmpty ? nil : $0 }
      let pendingGraduationYear = Self.stringValue(metadata["pending_graduation_year"]).flatMap(Int.init)
      let pendingZip = Self.stringValue(metadata["pending_zip_code"]).flatMap { $0.isEmpty ? nil : $0 }
      guard pendingSport != nil || pendingGraduationYear != nil || pendingZip != nil else { return }

      var details: PlayerDetails = try await preferenceService.fetchPreferences(category: .player, userId: userId) ?? .default
      var didChange = false

      if let pendingSport, (details.primarySport ?? "").isEmpty {
        details.primarySport = pendingSport
        didChange = true
      }
      if let pendingGraduationYear, details.graduationYear == nil {
        details.graduationYear = pendingGraduationYear
        didChange = true
      }
      if let gender = Self.stringValue(metadata["pending_gender"]), !gender.isEmpty, (details.gender ?? "").isEmpty {
        details.gender = gender
        didChange = true
      }

      // Zip first: a saved sport marks the answers as applied, so stopping between the two must leave them pending.
      // It doesn't depend on `didChange`: a signup can save the sport and year on the server but not the zip.
      if let pendingZip { try await saveZipIfNeverSaved(pendingZip, userId: userId) }

      guard didChange else { return }
      guard await isSignedIn(userId) else { return }
      _ = try await preferenceService.savePreferences(category: .player, userId: userId, data: details)

      let gradYear = pendingGraduationYear.map(String.init) ?? "nil"
      logger.info("Flushed pending onboarding step 1: sport=\(pendingSport ?? "nil"), gradYear=\(gradYear)")
    } catch {
      logger.error("Failed to flush pending onboarding step 1: \(error.localizedDescription)")
    }
  }

  /// Only a location never saved: one the athlete emptied still has its row. An unreadable one throws.
  private func saveZipIfNeverSaved(_ zip: String, userId: String) async throws {
    let savedLocation: HomeLocation? = try await preferenceService.fetchPreferences(category: .location, userId: userId)
    guard savedLocation == nil else { return }
    var location = HomeLocation.default
    location.zip = zip
    guard await isSignedIn(userId) else { return }
    _ = try await preferenceService.savePreferences(category: .location, userId: userId, data: location)
  }

  private func isSignedIn(_ userId: String) async -> Bool {
    (try? await supabaseManager.currentAuthUserId()) == userId.lowercased()
  }

  private static func stringValue(_ json: AnyJSON?) -> String? {
    guard case let value as String = json?.value else { return nil }
    return value
  }
}
