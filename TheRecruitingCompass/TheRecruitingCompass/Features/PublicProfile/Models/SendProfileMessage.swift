import Foundation

/// Which contact channel(s) a coach exposes for sending a profile.
enum SendProfileChannelOption: Equatable {
    case email
    case text
    case both
    case none
}

/// The channel actually used for a send — drives interaction logging.
enum SendProfileChannel: Equatable {
    case email
    case text
}

/// Everything the composers and the send-logger need, resolved once when the
/// user taps "Send Profile".
struct SendProfileMessage: Equatable {
    let coachId: String
    let schoolId: String
    let familyUnitId: String
    let coachEmail: String?
    let coachPhone: String?
    let subject: String
    let emailBody: String
    let textBody: String
    let url: URL
}

/// The outcome of preparing a send: which UI the view should present next.
enum SendProfilePreparation: Equatable {
    case email(SendProfileMessage)
    case text(SendProfileMessage)
    case choice(SendProfileMessage)
    /// No usable email/phone on the coach — fall back to the system share sheet.
    case share(URL)
    case notPublished
    /// A self-signed-up 13-17 player's guardian hasn't confirmed yet — sharing stays
    /// locked even if the profile is already published.
    case guardianPending
    case failed
}

/// Pure copy + channel-selection logic. No async, no services — trivially testable.
enum SendProfileCopy {
    /// Same style as the template library: "Sam Carter · 2028 3B/2B · Recruiting profile".
    static func subject(playerName: String?, graduationYear: Int?, positions: String) -> String {
        let recruit = [graduationYear.map(String.init) ?? "", positions.trimmingCharacters(in: .whitespaces)]
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return [playerName ?? "", recruit, "Recruiting profile"].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Written by whoever is sending: the athlete says "my", a parent names the athlete when there is a name.
    static func emailBody(
        playerName: String?, senderName: String?, sentByAthlete: Bool, coachLastName: String, url: URL
    ) -> String {
        let whose = sentByAthlete ? "my" : "\(playerName ?? "my athlete")'s"
        // The athlete's question to ask, not a parent's.
        let question = sentByAthlete ? "What would you want to see from me next?\n\n" : ""
        let signature = senderName.map { "\n\($0)" } ?? ""
        return """
        \(CoachSalutation.text(lastName: coachLastName)),

        I'd like to share \(whose) recruiting profile with you:
        \(url.absoluteString)

        \(question)Thank you,\(signature)
        """
    }

    static func textBody(playerName: String?, graduationYear: Int?, url: URL) -> String {
        guard let playerName else { return "Recruiting profile: \(url.absoluteString)" }
        let namePrefix = graduationYear.map { "\($0) \(playerName)" } ?? playerName
        return "\(namePrefix) — recruiting profile: \(url.absoluteString)"
    }

    static func channel(email: String?, phone: String?) -> SendProfileChannelOption {
        switch (email, phone) {
        case (.some, .some): return .both
        case (.some, .none): return .email
        case (.none, .some): return .text
        case (.none, .none): return .none
        }
    }
}
