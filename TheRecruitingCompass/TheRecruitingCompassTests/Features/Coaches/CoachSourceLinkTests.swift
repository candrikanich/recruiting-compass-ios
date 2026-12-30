import Foundation
import Testing
@testable import TheRecruitingCompass

private let athletics = "https://ohiostatebuckeyes.com"
private let website = "https://www.osu.edu"

private func school(
  _ id: String = "osu", name: String = "Ohio State", location: String? = nil, city: String? = nil,
  website: String? = nil, athleticsUrl: String? = nil
) -> School {
  School(
    id: id, userId: "u", name: name, location: location, city: city, state: nil, division: nil, conference: nil,
    ranking: nil, isFavorite: false, website: website, faviconUrl: nil, twitterHandle: nil, instagramHandle: nil,
    athleticsUrl: athleticsUrl, ncaaId: nil, status: "interested", statusChangedAt: nil, notes: nil, pros: [],
    cons: [], offerDetails: nil, academicInfo: nil, amenities: nil, coachingPhilosophy: nil, coachingStyle: nil,
    recruitingApproach: nil, communicationStyle: nil, successMetrics: nil, familyUnitId: "f", createdBy: nil,
    updatedBy: nil, createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z")
}

@Suite("Where the add-coach form says to look (#1021)")
struct CoachSourceLinkTests {
  @Test func prefersTheAthleticsSite_savedThenLookedUp_thenTheWebsite() {
    let saved = CoachSourceLink(school: school(website: website, athleticsUrl: athletics), lookedUpAthletics: nil)
    #expect(saved?.url.absoluteString == athletics)
    #expect(saved?.title == "Ohio State athletics site")

    let found = CoachSourceLink(school: school(website: website), lookedUpAthletics: athletics)
    #expect(found?.url.absoluteString == athletics)

    let main = CoachSourceLink(school: school(website: website), lookedUpAthletics: nil)
    #expect(main?.url.absoluteString == website)
    #expect(main?.title == "Ohio State website")

    #expect(CoachSourceLink(school: school(), lookedUpAthletics: nil) == nil)
  }

  @Test(arguments: ["javascript:alert(1)", " https://x.com", "osu.edu", "ftp://osu.edu", "tel:5551234567", "https://", ""])
  func neverLinksToAnythingButAWebAddress(_ bad: String) {
    #expect(CoachSourceLink(school: school(website: bad, athleticsUrl: bad), lookedUpAthletics: bad) == nil)
  }

  @Test func voiceOverSaysTheLinkLeavesTheApp() {
    let link = CoachSourceLink(school: school(website: website), lookedUpAthletics: nil)
    #expect(link?.accessibilityLabel == "Ohio State website, opens in your browser")
  }

  /// Web saves only `location`; iOS saves `city` too.
  @Test func cityComesFromTheCity_elseTheLocation() {
    #expect(school(location: "Elsewhere, OH", city: "Kent").lookupCity == "Kent")
    #expect(school(location: "Kent, OH").lookupCity == "Kent")
    #expect(school(location: "Kent, OH", city: "  ").lookupCity == "Kent")
    #expect(school(location: "").lookupCity == nil)
  }
}

@Suite("Looking up a missing athletics site (#1021)")
@MainActor
struct AddCoachLookupTests {
  private final class Lookup {
    var asked: [String] = []
    var answer: @MainActor () async throws -> String? = { nil }
  }

  private let lookup = Lookup()

  private func form(
    _ schools: [School], preselected: String? = "osu", locks: Bool = false
  ) async -> AddCoachViewModel {
    let service = MockCoachesService()
    service.mockSchools = schools
    let lookup = lookup
    let sut = AddCoachViewModel(
      coachesService: service, familyUnitId: "f", userId: "u", preselectedSchoolId: preselected,
      locksPreselectedSchool: locks,
      findAthleticsSite: { name, city in
        lookup.asked.append("\(name)|\(city ?? "")")
        return try await lookup.answer()
      })
    await sut.loadSchools()
    return sut
  }

  @Test func asksWithNameAndCity_andLinksToWhatItFinds() async {
    lookup.answer = { athletics }
    let sut = await form([school(location: "Columbus, OH", website: website)])
    #expect(sut.coachSource?.url.absoluteString == website, "shown before the lookup answers")
    await sut.findMissingAthleticsSite()
    #expect(lookup.asked == ["Ohio State|Columbus"])
    #expect(sut.coachSource?.url.absoluteString == athletics)
  }

  @Test func savedAddress_isUsedWithoutAsking() async {
    let sut = await form([school(athleticsUrl: athletics)])
    await sut.findMissingAthleticsSite()
    #expect(lookup.asked.isEmpty)
  }

  @Test func malformedAddress_isLookedUp() async {
    lookup.answer = { athletics }
    let sut = await form([school(athleticsUrl: "osu.edu")])
    await sut.findMissingAthleticsSite()
    #expect(sut.coachSource?.url.absoluteString == athletics)
  }

  @Test func failedLookup_leavesTheFormUsableAndSilent() async {
    lookup.answer = { throw URLError(.notConnectedToInternet) }
    let sut = await form([school()])
    await sut.findMissingAthleticsSite()
    #expect(sut.coachSource == nil)
    #expect(sut.submitError == nil)
    #expect(sut.isFormVisible)
  }

  @Test func aLateAnswer_neverLandsOnAnotherSchool() async {
    let sut = await form([school(), school("kent", name: "Kent State")])
    lookup.answer = {
      sut.formState.selectedSchoolId = "kent"
      return athletics
    }
    await sut.findMissingAthleticsSite()
    #expect(sut.selectedSchool?.id == "kent")
    #expect(sut.coachSource == nil)
  }

  @Test func fromHome_theSchoolCanBeChanged_andAReloadKeepsTheChoice() async {
    let sut = await form([school(), school("kent", name: "Kent State")])
    #expect(sut.formState.selectedSchoolId == "osu")
    #expect(!sut.isSchoolLocked)
    sut.formState.selectedSchoolId = "kent"
    await sut.loadSchools()
    #expect(sut.formState.selectedSchoolId == "kent")
  }

  @Test func fromASchoolsPage_itStaysLocked() async {
    #expect(await form([school()], locks: true).isSchoolLocked)
  }
}

@Suite("GET /api/schools/metadata-lookup (#1021)", .serialized)
struct SchoolMetadataLookupTests {
  private func lookup(status: Int = 200, _ body: String, capture: @escaping @Sendable (URLRequest) -> Void = { _ in })
    -> SchoolMetadataLookup {
    SchoolMetadataLookup(
      baseURL: URL(string: "https://api.test.invalid"), accessToken: { "tok-1" },
      send: { request in
        capture(request)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        return (Data(body.utf8), response)
      })
  }

  @Test func sendsNameAndCityWithTheSession() async throws {
    nonisolated(unsafe) var sent: URLRequest?
    let site = try await lookup(#"{"success":true,"data":{"mascot":null,"athleticsUrl":"https://12thman.com"}}"#) {
      sent = $0
    }.athleticsSite(name: "Texas A&M", city: "College Station")

    #expect(site == "https://12thman.com")
    #expect(sent?.url?.path == "/api/schools/metadata-lookup")
    #expect(sent?.url?.query(percentEncoded: true) == "name=Texas%20A%26M&city=College%20Station")
    #expect(sent?.value(forHTTPHeaderField: "Authorization") == "Bearer tok-1")
  }

  @Test func unknownSchool_isNil_andAServerErrorThrows() async throws {
    let unknown = try await lookup(#"{"success":true,"data":{"athleticsUrl":null}}"#).athleticsSite(name: "X", city: nil)
    #expect(unknown == nil)
    await #expect(throws: (any Error).self) {
      _ = try await lookup(status: 401, "{}").athleticsSite(name: "X", city: nil)
    }
  }
}
