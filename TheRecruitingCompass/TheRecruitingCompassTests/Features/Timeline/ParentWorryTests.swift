import XCTest
@testable import TheRecruitingCompass

final class ParentWorryTests: XCTestCase {
    func testDatasetHasFifteenEntries() {
        XCTAssertEqual(ParentWorry.all.count, 15)
    }

    func testAllPhasesNonEmpty() {
        for worry in ParentWorry.all {
            XCTAssertFalse(worry.phases.isEmpty, "\(worry.id) has no phases")
        }
    }

    /// Web's `parentWorries.ts`: silence may be contact rules, and the note never says it is.
    func testSilentCoachAnswersMatchWeb() {
        XCTAssertEqual(
            ParentWorry.all.first { $0.id == "sophomore-no-contact" }?.answer,
            "Yes, this is very normal. In many sports, NCAA rules don't let Division I coaches write back until "
                + "after sophomore year or later. Most coaches also don't actively recruit until junior year. Some may "
                + "start reaching out to sophomores at showcases or camps, but silence at this point doesn't mean "
                + "anything. Focus on attending showcases, maintaining academics, and improving skills.")
        XCTAssertEqual(
            ParentWorry.all.first { $0.id == "all-silent-coaches" }?.answer,
            "There can be many reasons, and you often can't tell which. NCAA contact rules may be one: they limit "
                + "when coaches can write back or meet in person, based on the sport, grade and time of year. Coaches "
                + "may also be busy with other classes. Check the school's page to see what coaches can do right now, "
                + "and stay in touch.")
    }

    func testForPhaseFiltersByPhase() {
        let junior = ParentWorry.forPhase(.junior)
        XCTAssertFalse(junior.isEmpty)
        XCTAssertTrue(junior.allSatisfy { $0.phases.contains(.junior) })
    }

    func testForPhaseSortedByCategoryAlphabetical() {
        let sorted = ParentWorry.forPhase(.senior)
        let cats = sorted.map { $0.category.rawValue }
        XCTAssertEqual(cats, cats.sorted(), "must be category-alphabetical")
    }

    func testCommittedFallsBackToSenior() {
        XCTAssertEqual(ParentWorry.forPhase(.committed).map(\.id),
                       ParentWorry.forPhase(.senior).map(\.id))
    }
}
