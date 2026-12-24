import Foundation
import OSLog
import UserNotifications
import UIKit
import Supabase

private let logger = Logger(
    subsystem: "com.chrisandrikanich.TheRecruitingCompass",
    category: "PushNotificationManager"
)

private struct DeviceTokenRow: Encodable {
    let userId: String
    let token: String
    let platform: String
    let environment: String
    enum CodingKeys: String, CodingKey {
        case userId = "user_id"; case token; case platform; case environment
    }
}

@MainActor
final class PushNotificationManager: NSObject, PushNotificationManaging {
    nonisolated deinit {}
    static let shared = PushNotificationManager()

    /// Kept across launches: signing out from the Face ID lock happens before this launch has registered,
    /// and must still remove the token so the account's notifications stop reaching this device.
    private(set) var currentTokenString: String? {
        get { defaults.string(forKey: Self.tokenKey) }
        set { defaults.set(newValue, forKey: Self.tokenKey) }
    }
    private static let tokenKey = "registeredDeviceToken"
    private let defaults: UserDefaults
    /// Most recent push-setup failure, surfaced in Notification Preferences.
    /// Registration used to fail with only a log line — the user's device
    /// never received push and nothing in the UI said so.
    private(set) var lastError: String?
    private let supabaseManager: SupabaseManager
    private let authManager: any AuthManaging
    /// Simulator remote-notification tokens are placeholders, not real APNs tokens — they
    /// can't receive a push. Registering them poisoned `device_tokens` with deliverable-looking
    /// rows that silently failed every APNs send. Injectable so unit tests (which run in the
    /// Simulator themselves) can exercise the real-device registration path.
    private let isRunningOnSimulator: Bool

    // Swift 6: singleton default arguments evaluate in the caller's isolation context,
    // not the callee's — resolve lazily in the body instead.
    init(
        supabaseManager: SupabaseManager? = nil,
        authManager: (any AuthManaging)? = nil,
        defaults: UserDefaults = .standard,
        isRunningOnSimulator: Bool = {
            #if targetEnvironment(simulator)
            true
            #else
            false
            #endif
        }()
    ) {
        self.supabaseManager = supabaseManager ?? SupabaseManager.shared
        self.authManager = authManager ?? AuthManager.shared
        self.defaults = defaults
        self.isRunningOnSimulator = isRunningOnSimulator
    }

    // MARK: - Permission

    func requestPermission() async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
                logger.info("Push permission granted: \(granted)")
                if granted { UIApplication.shared.registerForRemoteNotifications() }
            } catch {
                logger.error("Push permission request failed: \(error.localizedDescription)")
                lastError = "Couldn't request notification permission. Try again from Settings."
            }
        case .authorized, .provisional, .ephemeral:
            // Already authorized: re-register on every launch so the stored device
            // token stays current after a reinstall, device restore, or APNs
            // environment change. Without this, a stale token lingers forever and
            // APNs rejects delivery with BadDeviceToken.
            UIApplication.shared.registerForRemoteNotifications()
        case .denied:
            break
        @unknown default:
            break
        }
    }

    // MARK: - Token

    func registerDeviceToken(_ token: Data) async {
        guard !isRunningOnSimulator else {
            logger.info("Simulator build — skipping device token registration")
            return
        }
        let hex = token.map { String(format: "%02.2hhx", $0) }.joined()
        guard let userId = authManager.user?.id else {
            logger.warning("No authenticated user — skipping device token registration")
            return
        }
        currentTokenString = hex
        await saveDeviceToken(hex, userId: userId)
    }

    private func saveDeviceToken(_ token: String, userId: String) async {
        do {
            try await supabaseManager.client
                .from("device_tokens")
                .upsert(
                    DeviceTokenRow(userId: userId, token: token, platform: "ios", environment: APNsEnvironment.current),
                    onConflict: "user_id,token"
                )
                .execute()
            logger.info("Device token upserted")
            lastError = nil
        } catch {
            logger.error("Device token upsert failed: \(error.localizedDescription)")
            lastError = "This device couldn't be registered for push notifications."
        }
    }

    func deleteDeviceToken() async {
        guard let token = currentTokenString,
              let userId = authManager.user?.id else { return }
        // Clear the stored token immediately so callers see nil even if the Supabase call fails.
        // If the deletion fails, the orphaned row is harmless — the next login for the same user
        // on this device will upsert the same token, and the row is keyed on (user_id, token).
        currentTokenString = nil
        do {
            try await supabaseManager.client
                .from("device_tokens")
                .delete()
                .eq("user_id", value: userId)
                .eq("token", value: token)
                .execute()
            logger.info("Device token deleted")
        } catch {
            logger.error("Device token deletion failed: \(error.localizedDescription)")
        }
        // Saved again when the device was registered while the removal was pending.
        if currentTokenString == token, authManager.user?.id == userId {
            await saveDeviceToken(token, userId: userId)
        }
    }

    // MARK: - Badge

    func syncBadgeCount() async {
        guard let userId = authManager.user?.id else { return }
        do {
            let response = try await supabaseManager.client
                .from("notifications")
                .select("id", head: true, count: .exact)
                .eq("user_id", value: userId)
                .is("read_at", value: nil)
                .execute()
            let count = response.count ?? 0
            do {
                try await UNUserNotificationCenter.current().setBadgeCount(count)
            } catch {
                logger.error("Badge sync setBadgeCount failed: \(error.localizedDescription)")
            }
        } catch {
            logger.error("Badge sync failed: \(error.localizedDescription)")
        }
    }

    func clearBadge() {
        Task {
            do {
                try await UNUserNotificationCenter.current().setBadgeCount(0)
            } catch {
                logger.error("Clear badge failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Navigation

    func handleNotificationTap(payload: [AnyHashable: Any]) -> NotificationDestination? {
        NotificationDestinationParser.destination(fromPayload: payload)
    }

    // MARK: - Testing

    #if DEBUG
    var currentTokenStringForTesting: String? { currentTokenString }
    #endif
}

// MARK: - UNUserNotificationCenterDelegate

extension PushNotificationManager: UNUserNotificationCenterDelegate {

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .badge])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        Task { @MainActor in
            let service = NotificationsServiceImpl(supabaseManager: .shared)
            let destination = await NotificationDestinationParser.resolveDestination(
                fromPayload: userInfo,
                fetchNotification: { await service.fetchNotification(id: $0) }
            )
            NotificationCenter.default.post(
                name: .pushNotificationTapped,
                object: nil,
                userInfo: ["destination": destination]
            )
        }
        completionHandler()
    }
}
