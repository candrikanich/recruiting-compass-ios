import Foundation

/// "What NOT to Stress About" reassurance messages, keyed by recruiting phase.
/// Ported verbatim from `recruiting-compass-web/utils/parentReassurance.ts` — do not
/// paraphrase strings; edit the web source first and re-port to keep parity.
struct ReassuranceMessage: Identifiable {
    let id: String
    let title: String
    let message: String
    let phases: [TimelinePhase]
    /// SF Symbol, mirroring the heroicon in web `utils/parentReassurance.ts`.
    let systemImage: String

    // swiftlint:disable line_length
    static let all: [ReassuranceMessage] = [
        ReassuranceMessage(
            id: "freshman-foundation",
            title: String(localized: "Freshman year is about foundation"),
            message: String(localized: "Your athlete doesn't need scholarship offers in 9th grade. This is the time to develop skills, build confidence, and enjoy the game. Recruiting will catch up naturally."),
            phases: [.freshman],
            systemImage: "building.2"
        ),
        ReassuranceMessage(
            id: "sophomore-normal-timeline",
            title: String(localized: "Normal recruiting timing"),
            message: String(localized: "Most athletes see serious recruiting activity start in junior year. If your athlete hasn't heard from coaches yet, they're right on schedule. This is completely normal."),
            phases: [.sophomore],
            systemImage: "calendar"
        ),
        ReassuranceMessage(
            id: "junior-late-bloomers",
            title: String(localized: "Late bloomers are very common"),
            message: String(localized: "Athletes develop at different rates. Many elite athletes weren't heavily recruited until late junior or even senior year. Your athlete still has plenty of time."),
            phases: [.junior],
            systemImage: "chart.line.uptrend.xyaxis"
        ),
        ReassuranceMessage(
            id: "junior-silence-ok",
            title: String(localized: "Silence from coaches is normal"),
            message: String(localized: "Coaches evaluate during specific periods and manage many recruits. A quiet month doesn't mean lack of interest. Stay engaged and keep communicating."),
            phases: [.junior],
            systemImage: "lock"
        ),
        ReassuranceMessage(
            id: "senior-late-offers",
            title: String(localized: "Many offers come senior year"),
            message: String(localized: "Senior year offers are common. Some programs actively recruit into the spring. If your athlete hasn't committed yet, opportunities still exist at all levels."),
            phases: [.senior],
            systemImage: "envelope.open"
        ),
        ReassuranceMessage(
            id: "senior-walkon-path",
            title: String(localized: "Walk-on is a legitimate path"),
            message: String(localized: "Walk-ons become key contributors and future pros. It's a valid way to play in college, even at top programs. Don't view it as a fallback."),
            phases: [.senior],
            systemImage: "rectangle.portrait.and.arrow.right"
        ),
        ReassuranceMessage(
            id: "all-social-media-lie",
            title: String(localized: "Social media isn't the full picture"),
            message: String(localized: "Recruiting highlight reels show the exceptions, not the norm. Most athletes have quiet recruiting processes. Your athlete's journey is unique and valid."),
            phases: [.freshman, .sophomore, .junior, .senior],
            systemImage: "iphone"
        ),
        ReassuranceMessage(
            id: "all-divisions-excellent",
            title: String(localized: "All divisions are excellent options"),
            message: String(localized: "D1, D2, D3, NAIA, and JUCO all offer great opportunities. Fit matters more than prestige. A smaller program with better academics might be perfect for your athlete."),
            phases: [.freshman, .sophomore, .junior, .senior],
            systemImage: "graduationcap"
        )
    ]
    // swiftlint:enable line_length

    static func forPhase(_ phase: TimelinePhase) -> [ReassuranceMessage] {
        let target: TimelinePhase = (phase == .committed) ? .senior : phase
        return all.filter { $0.phases.contains(target) }
    }
}
