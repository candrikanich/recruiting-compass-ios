import XCTest
@testable import TheRecruitingCompass

final class PublicProfileDataTests: XCTestCase {
    nonisolated deinit {}

    func testConstructsWithAllSectionsNil() {
        let data = PublicProfileData(
            playerName: "Jordan Rivera", photoUrl: nil,
            headerColor: .slate, bio: nil,
            academics: nil, credentials: nil, metrics: nil, film: nil,
            lookingFor: nil, valuesTags: [], teamHistory: nil, awards: nil,
            social: nil, commitmentStatus: .uncommitted, committedSchoolName: nil,
            updatedAt: nil, visibleSectionOrder: []
        )
        XCTAssertEqual(data.playerName, "Jordan Rivera")
        XCTAssertNil(data.credentials)
        XCTAssertNil(data.metrics)
        XCTAssertTrue(data.valuesTags.isEmpty)
    }

    func testSocialSectionIsEmptyWhenAllHandlesBlank() {
        let empty = PublicProfileData.SocialSection(
            twitterHandle: "  ", instagramHandle: "", tiktokHandle: nil, facebookUrl: nil)
        XCTAssertTrue(empty.isEmpty)

        let filled = PublicProfileData.SocialSection(
            twitterHandle: "@player", instagramHandle: nil, tiktokHandle: nil, facebookUrl: nil)
        XCTAssertFalse(filled.isEmpty)
    }

    func testEquatableAcrossNestedSections() {
        let a = PublicProfileData.FilmItem(title: "Senior Highlights", url: "https://x/y")
        let b = PublicProfileData.FilmItem(title: "Senior Highlights", url: "https://x/y")
        XCTAssertEqual(a, b)
    }

    func testFilmItemLinkURLOnlyForHttpAndHttps() {
        func link(_ url: String) -> URL? { PublicProfileData.FilmItem(title: nil, url: url).linkURL }
        XCTAssertEqual(link("https://hudl.com/x")?.host, "hudl.com")
        XCTAssertNotNil(link("HTTP://hudl.com/x"))
        for bad in ["javascript:alert(1)", "data:text/html,hi", "file:///etc/hosts", "ftp://x/y", "hudl.com/x"] {
            XCTAssertNil(link(bad), bad)
        }
    }

    func testFilmItemsDropNonHttpRows() {
        func video(_ url: String, _ title: String?) -> VideoLink {
            VideoLink(id: url, userId: "u", familyUnitId: "f", platform: .hudl, url: url, title: title, position: 0,
                      healthStatus: .unknown, lastHealthCheck: nil, createdAt: nil, updatedAt: nil)
        }
        let items = PublicProfileViewModel.buildFilm(from: [
            video("https://hudl.com/x", "Hudl"), video("javascript:alert(1)", "Bad"),
            video("hudl.com/y", nil), video("http://youtu.be/z", nil)
        ])
        XCTAssertEqual(items.map(\.url), ["https://hudl.com/x", "http://youtu.be/z"])
        XCTAssertTrue(PublicProfileViewModel.buildFilm(from: [video("ftp://x", nil)]).isEmpty)
    }

    func testMetricEntryIdentifiableByKey() {
        let entry = PublicProfileData.MetricEntry(
            key: "batting_avg", label: "Batting Average", value: ".410", unit: "", verified: true, sourceAndDate: "Coach, Oct 4, 2026"
        )
        XCTAssertEqual(entry.id, "batting_avg")
    }

    func testTeamHistoryEntryContactOnlyWhenPresent() {
        let noContact = PublicProfileData.TeamHistoryEntry(
            name: "Central HS", level: "12th grade", coach: "Coach Lee", contact: nil, years: nil
        )
        XCTAssertNil(noContact.contact)

        let withContact = PublicProfileData.TeamHistoryEntry(
            name: "Travel Elite", level: "Travel", coach: "Coach Diaz", contact: "555-0100", years: "2024-2025"
        )
        XCTAssertEqual(withContact.contact, "555-0100")
    }
}
