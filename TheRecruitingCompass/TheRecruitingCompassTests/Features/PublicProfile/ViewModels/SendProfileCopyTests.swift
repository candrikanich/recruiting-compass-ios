import XCTest
@testable import TheRecruitingCompass

/// Pure copy + channel-selection logic for Send Profile — no async, no services.
final class SendProfileCopyTests: XCTestCase {
    nonisolated deinit {}

    private let url = URL(string: "https://app.example.com/p/sam?ref=abcd1234")!

    // MARK: - Subject

    func testSubjectIncludesGradYearNameAndPositions() {
        let subject = SendProfileCopy.subject(
            playerName: "Sam Carter", graduationYear: 2028, positions: "3B/2B"
        )
        XCTAssertEqual(subject, "Sam Carter · 2028 3B/2B · Recruiting profile")
    }

    func testSubjectOmitsGradYearWhenMissing() {
        let subject = SendProfileCopy.subject(
            playerName: "Sam Carter", graduationYear: nil, positions: "3B/2B"
        )
        XCTAssertEqual(subject, "Sam Carter · 3B/2B · Recruiting profile")
    }

    func testSubjectOmitsPositionsWhenEmpty() {
        let subject = SendProfileCopy.subject(
            playerName: "Sam Carter", graduationYear: 2028, positions: ""
        )
        XCTAssertEqual(subject, "Sam Carter · 2028 · Recruiting profile")
    }

    // MARK: - Email body

    func testEmailBodyGreetsCoachByLastNameAndIncludesURL() {
        let body = SendProfileCopy.emailBody(
            playerName: "Sam Carter", senderName: "Pat Carter", sentByAthlete: false,
            coachLastName: "Smith", url: url
        )
        XCTAssertTrue(body.hasPrefix("Coach Smith,"), body)
        XCTAssertTrue(body.contains("Sam Carter's recruiting profile"), body)
        XCTAssertTrue(body.contains(url.absoluteString), body)
    }

    func testEmailBodyFallsBackToGenericGreetingWhenLastNameBlank() {
        let body = SendProfileCopy.emailBody(
            playerName: "Sam Carter", senderName: nil, sentByAthlete: true, coachLastName: "  ", url: url
        )
        XCTAssertTrue(body.hasPrefix("Coach,"), body)
        XCTAssertTrue(body.hasSuffix("Thank you,"), body)
    }

    /// Same words as web `sendProfile.spec.ts`.
    func testEmailBodyIsInTheAthletesOwnWordsWhenTheySendIt() {
        let body = SendProfileCopy.emailBody(
            playerName: "Sam Carter", senderName: "Sam Carter", sentByAthlete: true,
            coachLastName: "Smith", url: url
        )
        XCTAssertEqual(body, """
        Coach Smith,

        I'd like to share my recruiting profile with you:
        \(url.absoluteString)

        What would you want to see from me next?

        Thank you,
        Sam Carter
        """)
    }

    func testEmailBodyIsSignedByTheParentWhenTheySendIt() {
        let body = SendProfileCopy.emailBody(
            playerName: "Sam Carter", senderName: "Pat Carter", sentByAthlete: false,
            coachLastName: "Smith", url: url
        )
        XCTAssertTrue(body.contains("share Sam Carter's recruiting profile"), body)
        XCTAssertTrue(body.hasSuffix("Thank you,\nPat Carter"), body)
        XCTAssertFalse(body.contains("What would you want"), body)
    }

    func testEmailBodyDoesNotDoubleCoachWhenItIsSavedInTheLastName() {
        for lastName in ["Coach Smith", " coach  Smith ", "Smith"] {
            let body = SendProfileCopy.emailBody(
                playerName: "Sam Carter", senderName: nil, sentByAthlete: true, coachLastName: lastName, url: url
            )
            XCTAssertTrue(body.hasPrefix("Coach Smith,"), body)
        }
        XCTAssertEqual(CoachSalutation.text(lastName: "Coachman"), "Coach Coachman")
    }

    /// Library templates greet the coach through this value.
    func testTemplateSalutationDoesNotDoubleCoach() {
        let context = ResolverContext(
            tables: ["coaches": ["last_name": "Coach Smith"]], prefs: [:], authored: [:], derived: [:],
            metrics: [], events: [], now: Date()
        )
        XCTAssertEqual(TemplateComputed.scalars["coachSalutation"]?(context), "Coach Smith")
    }

    // MARK: - Text body

    func testTextBodyIsShortAndIncludesURL() {
        let body = SendProfileCopy.textBody(
            playerName: "Sam Carter", graduationYear: 2028, url: url
        )
        XCTAssertTrue(body.contains("2028 Sam Carter"), body)
        XCTAssertTrue(body.contains(url.absoluteString), body)
    }

    // MARK: - Channel selection

    func testChannelEmailOnly() {
        XCTAssertEqual(SendProfileCopy.channel(email: "c@x.edu", phone: nil), .email)
    }

    func testChannelTextOnly() {
        XCTAssertEqual(SendProfileCopy.channel(email: nil, phone: "5551234"), .text)
    }

    func testChannelBoth() {
        XCTAssertEqual(SendProfileCopy.channel(email: "c@x.edu", phone: "5551234"), .both)
    }

    func testChannelNone() {
        XCTAssertEqual(SendProfileCopy.channel(email: nil, phone: nil), .none)
    }
}
