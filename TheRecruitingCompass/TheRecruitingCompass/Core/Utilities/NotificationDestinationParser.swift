import Foundation

enum NotificationDestinationParser {

    static func destination(from notification: AppNotification) -> NotificationDestination? {
        if let actionUrl = notification.actionUrl {
            return destination(fromActionUrl: actionUrl)
        }
        guard let entityType = notification.relatedEntityType else { return nil }
        return destination(
            entityType: entityType,
            primaryId: primaryId(for: entityType, notification: notification),
            fallbackId: notification.relatedEntityId
        )
    }

    static func destination(fromPayload payload: [AnyHashable: Any]) -> NotificationDestination? {
        guard let entityType = payload["related_entity_type"] as? String,
              let entityId   = payload["related_entity_id"]   as? String else { return nil }
        return destination(entityType: entityType, primaryId: entityId, fallbackId: nil)
    }

    /// Push tap routing for payloads that may not name an entity. `family_update` rows carry only `action_url`
    /// in the database and the APNs payload carries just `notification_id`, so look the row up. A tap that still
    /// resolves to nothing opens the notifications list instead of doing nothing.
    static func resolveDestination(
        fromPayload payload: [AnyHashable: Any],
        fetchNotification: (String) async -> AppNotification?
    ) async -> NotificationDestination {
        if let direct = destination(fromPayload: payload) { return direct }
        if let id = payload["notification_id"] as? String,
           let row = await fetchNotification(id),
           let routed = destination(from: row) {
            return routed
        }
        return .notificationsList
    }

    // MARK: - Private

    private static func primaryId(for entityType: String, notification: AppNotification) -> String? {
        switch entityType {
        case "coach":       return notification.relatedCoachId
        case "school":      return notification.relatedSchoolId
        case "offer":       return notification.relatedOfferId
        case "event":       return notification.relatedEventId
        // AppNotification has no relatedInteractionId — intentionally falls back to relatedEntityId
        default:            return nil
        }
    }

    private static func destination(
        entityType: String,
        primaryId: String?,
        fallbackId: String?
    ) -> NotificationDestination? {
        // No id needed — the drafts screen lists everything pending, not one draft.
        if entityType == "inbound_email_draft" { return .inboundDraftsList }
        // Same: the row points at one lead, but iOS has no per-lead screen, only the profile area.
        if entityType == "profile_contact" { return .profileContacts }
        if entityType == "recommendation" { return .recommendationLetters }
        guard let id = primaryId ?? fallbackId else { return nil }
        switch entityType {
        case "coach":       return .coachDetail(id: id)
        case "school":      return .schoolDetail(id: id)
        case "offer":       return .offerDetail(id: id)
        case "event":       return .eventDetail(id: id)
        case "interaction": return .interactionDetail(id: id)
        default:            return nil
        }
    }

    private static func destination(fromActionUrl url: String) -> NotificationDestination? {
        // Coach URLs use the highlight= query param form only (e.g. /coaches?highlight=<id>).
        // Path-style /coaches/<id> is not a valid coach URL in this app.
        if url.contains("/inbox/inbound-drafts") {
            return .inboundDraftsList
        } else if url.hasPrefix("/recommendations") {
            return .recommendationLetters
        } else if url.contains("/settings/player-details") {
            return url.contains("tab=inbox") ? .profileContacts : nil
        } else if url.contains("/settings/family-management") {
            return .familyManagement
        } else if url.contains("/coaches") {
            return extractId(from: url, pattern: "highlight=").map { .coachDetail(id: $0) }
        } else if url.contains("/schools/") {
            return lastPathComponent(of: url).map { .schoolDetail(id: $0) }
        } else if url.contains("/offers") {
            return extractId(from: url, pattern: "highlight=").map { .offerDetail(id: $0) }
        } else if url.contains("/events/") {
            return lastPathComponent(of: url).map { .eventDetail(id: $0) }
        } else if url.contains("/interactions/") {
            return lastPathComponent(of: url).map { .interactionDetail(id: $0) }
        }
        return nil
    }

    private static func extractId(from url: String, pattern: String) -> String? {
        guard let range = url.range(of: pattern) else { return nil }
        let after = url[range.upperBound...]
        return after.components(separatedBy: "&").first.map { String($0) }
    }

    private static func lastPathComponent(of url: String) -> String? {
        let component = url.components(separatedBy: "/").last
        return component.flatMap { $0.isEmpty ? nil : $0.components(separatedBy: "?").first }
    }
}
