import Foundation
import UIKit
import Observation
import OSLog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "ProfileViewModel")

@Observable
@MainActor
final class ProfileViewModel {

  nonisolated deinit {}

    // MARK: - Section 1: Profile Photo

    var isUploadingPhoto = false
    var photoError: String?
    var showRemovePhotoConfirm = false

    // MARK: - Section 2: Personal Information

    var fullName: String = ""
    var dateOfBirth: String = ""
    var isSavingPersonalInfo = false
    var personalInfoMessage: SectionMessage?
    /// Server's reason the date of birth was rejected; shown on the field, not as a generic save failure.
    var dateOfBirthError: String?

    // MARK: - Section 3: Email

    var isEmailFormExpanded = false
    var newEmail: String = ""
    var emailCurrentPassword: String = ""
    var isSavingEmail = false
    var emailMessage: SectionMessage?
    /// Set only while a change request is pending; the view renders exactly this text.
    private(set) var emailPendingMessage: String?

    /// Mirrors web `EMAIL_CHANGE_PENDING_COPY`. Assumes hosted "Secure email change" stays on: both inboxes get
    /// a link and the change completes only after both are confirmed (web#2252).
    static let emailChangePendingMessage =
        "We sent confirmation links to your new address and your current address. Open both: your email "
        + "changes only after both are confirmed. Until then you keep signing in with your current email. "
        + "After it changes, we'll ask you to verify your new address."

    // MARK: - Section 4: Password

    var currentPassword: String = ""
    var newPassword: String = ""
    var confirmPassword: String = ""
    var isSavingPassword = false
    var passwordMessage: SectionMessage?

    // MARK: - Section 6: Data & Privacy

    enum DeletionState {
        case noRequest
        case confirmStep
        case pending(scheduledFor: Date)
    }

    var deletionState: DeletionState = .noRequest
    var isLoadingDeletion = false
    var deletionError: String?

    // MARK: - Data export state

    var isExportingData = false
    var exportDownloadURL: URL?
    var exportError: String?

    // MARK: - Shared types

    enum SectionMessage {
        case success(String)
        case error(String)

        var text: String {
            switch self {
            case .success(let msg), .error(let msg): return msg
            }
        }
        var isSuccess: Bool {
            if case .success = self { return true }
            return false
        }
    }

    // MARK: - Services

    private let profileService: ProfileManaging
    private let photoService: ProfilePhotoManaging
    private let authManager: AuthManager
    private let sharedItems: SharedItemsInbox

    init(
        profileService: ProfileManaging? = nil,
        photoService: ProfilePhotoManaging? = nil,
        authManager: AuthManager? = nil,
        sharedItems: SharedItemsInbox? = nil
    ) {
        self.profileService = profileService ?? ProfileServiceImpl()
        self.photoService = photoService ?? ProfilePhotoServiceImpl()
        self.authManager = authManager ?? .shared
        self.sharedItems = sharedItems ?? .shared
    }

    // MARK: - Load

    func loadInitialState() {
        guard let user = authManager.user else { return }
        fullName = user.fullName ?? ""
        dateOfBirth = user.dateOfBirth ?? ""
    }

    func loadDeletionStatus() async {
        isLoadingDeletion = true
        defer { isLoadingDeletion = false }
        let userId = sharedItems.ownerId
        do {
            let requestedAt = try await profileService.getDeletionStatus()
            if let date = requestedAt {
                let scheduledFor = AccountDeletion.date(requestedAt: date)
                deletionState = .pending(scheduledFor: scheduledFor)
                sharedItems.accountDeletionChanged(to: scheduledFor, for: userId)
            } else {
                deletionState = .noRequest
                sharedItems.accountDeletionChanged(to: nil, for: userId)
            }
        } catch {
            // intentionally silent to the user: worst case the UI offers the
            // deletion request flow again, and a second request restarts the 30 days.
            logger.warning("Could not fetch deletion status: \(error.localizedDescription)")
            deletionState = .noRequest
        }
    }

    // MARK: - Section 1: Photo actions

    func uploadPhoto(_ image: UIImage) async {
        guard let userId = authManager.user?.id else { return }
        isUploadingPhoto = true
        photoError = nil
        defer { isUploadingPhoto = false }

        do {
            let url = try await photoService.upload(image: image, userId: userId)
            updateCachedUser(for: userId) { user in
                user.withProfile(fullName: user.fullName, dateOfBirth: user.dateOfBirth, profilePhotoUrl: url)
            }
        } catch {
            logger.error("Photo upload failed: \(error.localizedDescription)")
            photoError = error.localizedDescription
        }
    }

    func removePhoto() async {
        guard let user = authManager.user, let url = user.profilePhotoUrl else { return }
        isUploadingPhoto = true
        photoError = nil
        defer { isUploadingPhoto = false }

        do {
            try await photoService.delete(userId: user.id, currentPhotoURL: url)
            updateCachedUser(for: user.id) { user in
                user.withProfile(fullName: user.fullName, dateOfBirth: user.dateOfBirth, profilePhotoUrl: nil)
            }
        } catch {
            logger.error("Photo remove failed: \(error.localizedDescription)")
            photoError = error.localizedDescription
        }
    }

    // MARK: - Section 2: Personal info

    var isPersonalInfoValid: Bool {
        !fullName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var hasUnsavedPersonalInfo: Bool {
        guard let user = authManager.user else { return false }
        return fullName.trimmingCharacters(in: .whitespacesAndNewlines) != (user.fullName ?? "")
            || dateOfBirth.trimmingCharacters(in: .whitespacesAndNewlines) != (user.dateOfBirth ?? "")
    }

    /// Saves what was typed before the page closes. False when it has to stay open to say what went wrong.
    func finishPersonalInfo() async -> Bool {
        guard hasUnsavedPersonalInfo else { return true }
        guard isPersonalInfoValid else {
            personalInfoMessage = .error("Enter your full name.")
            return false
        }
        return await storePersonalInfo()
    }

    func savePersonalInfo() async {
        guard await storePersonalInfo() else { return }
        personalInfoMessage = .success("Saved!")
        try? await Task.sleep(for: .seconds(2))
        if personalInfoMessage?.isSuccess == true { personalInfoMessage = nil }
    }

    private func storePersonalInfo() async -> Bool {
        guard isPersonalInfoValid, !isSavingPersonalInfo else { return false }
        isSavingPersonalInfo = true
        personalInfoMessage = nil
        dateOfBirthError = nil
        defer { isSavingPersonalInfo = false }
        let requester = authManager.user?.id

        let trimmedName = fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        let dobVal = dateOfBirth.trimmingCharacters(in: .whitespacesAndNewlines)

        do {
            try await profileService.updatePersonalInfo(
                fullName: trimmedName,
                dateOfBirth: dobVal.isEmpty ? nil : dobVal
            )
            updateCachedUser(for: requester) { user in
                let updated = user.withProfile(
                    fullName: trimmedName,
                    dateOfBirth: dobVal.isEmpty ? nil : dobVal,
                    profilePhotoUrl: user.profilePhotoUrl
                )
                // The database turns analytics off when a date of birth first makes someone under 18
                // (web#2478); mirror it so this device stops now, not at the next launch.
                let wasMinor = user.dateOfBirth.map { COPPAHelper.requiresGuardianInvite($0) } ?? false
                guard !wasMinor, COPPAHelper.requiresGuardianInvite(dobVal) else { return updated }
                Analytics.applyConsent(optOut: true)
                return updated.withAnalyticsOptOut(true)
            }
            return true
        } catch ProfileServiceError.dateOfBirth(let message) {
            logger.error("Personal info save rejected the date of birth")
            dateOfBirthError = message
        } catch {
            logger.error("Personal info save failed: \(error.localizedDescription)")
            personalInfoMessage = .error("Failed to save. Please try again.")
        }
        return false
    }

    // MARK: - Section 3: Email

    func submitEmailChange() async {
        guard !isSavingEmail else { return }
        isSavingEmail = true
        emailMessage = nil
        emailPendingMessage = nil
        defer { isSavingEmail = false }

        do {
            try await profileService.changeEmail(newEmail: newEmail, currentPassword: emailCurrentPassword)
            isEmailFormExpanded = false
            newEmail = ""
            emailCurrentPassword = ""
            emailPendingMessage = Self.emailChangePendingMessage
        } catch let error as ProfileServiceError {
            logger.error("Email change failed: \(error.localizedDescription)")
            emailMessage = .error(error.errorDescription ?? "Failed to update email.")
        } catch {
            emailMessage = .error("Failed to update email.")
        }
    }

    // MARK: - Section 4: Password

    var passwordsMatch: Bool { newPassword == confirmPassword }

    var isPasswordFormValid: Bool {
        !currentPassword.isEmpty && newPassword.count >= 8 && passwordsMatch
    }

    func savePassword() async {
        guard isPasswordFormValid, !isSavingPassword else { return }
        isSavingPassword = true
        passwordMessage = nil
        defer { isSavingPassword = false }

        do {
            try await profileService.changePassword(currentPassword: currentPassword, newPassword: newPassword)
            currentPassword = ""
            newPassword = ""
            confirmPassword = ""
            passwordMessage = .success("Password updated!")
            try? await Task.sleep(for: .seconds(2))
            passwordMessage = nil
        } catch let error as ProfileServiceError {
            logger.error("Password change failed: \(error.localizedDescription)")
            passwordMessage = .error(error.errorDescription ?? "Failed to change password.")
        } catch {
            passwordMessage = .error("Failed to change password.")
        }
    }

    // MARK: - Section 6: Deletion

    func beginDeletionRequest() {
        deletionState = .confirmStep
    }

    func cancelDeletionConfirm() {
        deletionState = .noRequest
    }

    func confirmDeletion() async {
        isLoadingDeletion = true
        deletionError = nil
        defer { isLoadingDeletion = false }
        let userId = sharedItems.ownerId
        do {
            try await profileService.requestDeletion()
            let scheduledFor = AccountDeletion.date(requestedAt: .now)
            deletionState = .pending(scheduledFor: scheduledFor)
            sharedItems.accountDeletionChanged(to: scheduledFor, for: userId)
        } catch {
            logger.error("Deletion request failed: \(error.localizedDescription)")
            deletionError = error.localizedDescription
            deletionState = .noRequest
        }
    }

    func cancelDeletionRequest() async {
        isLoadingDeletion = true
        deletionError = nil
        defer { isLoadingDeletion = false }
        let userId = sharedItems.ownerId
        do {
            try await profileService.cancelDeletion()
            deletionState = .noRequest
            sharedItems.accountDeletionChanged(to: nil, for: userId)
        } catch {
            logger.error("Cancel deletion failed: \(error.localizedDescription)")
            deletionError = error.localizedDescription
        }
    }

    // MARK: - Data export

    func requestDataExport() async {
        guard !isExportingData else { return }
        isExportingData = true
        exportError = nil
        defer { isExportingData = false }

        do {
            exportDownloadURL = try await profileService.requestDataExport()
        } catch {
            logger.error("Data export failed: \(error.localizedDescription)")
            exportError = error.localizedDescription
        }
    }

    // MARK: - Private

    /// Drops the edit when the account has changed since the save was sent.
    private func updateCachedUser(for userId: String?, _ transform: (User) -> User) {
        guard let user = authManager.user, user.id == userId else { return }
        authManager.updateUser(transform(user))
    }
}
