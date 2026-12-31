import XCTest
@testable import TheRecruitingCompass

/// Messages about one film: the athlete picks or pastes it, and "New film" waits for it.
/// Cases match web `filmTemplates.spec.ts` and `MissingInfoStep.spec.ts`.
@MainActor
final class QuickCommunicationFilmTests: XCTestCase {
  nonisolated deinit {}

  private static func film(_ id: String, position: Int, title: String? = nil,
                           health: VideoLinkHealth = .healthy) -> VideoLink {
    VideoLink(id: id, userId: "a1", familyUnitId: nil, platform: .youtube,
              url: "https://example.com/\(id)", title: title, position: position,
              healthStatus: health, lastHealthCheck: nil, createdAt: nil, updatedAt: nil)
  }

  private func makeVM(films: [VideoLink]) async -> QuickCommunicationViewModel {
    let videos = MockVideoLinksService()
    videos.links = films
    let vm = QuickCommunicationViewModel(
      coach: Coach(id: "c1", firstName: "Sam", lastName: "Smith", email: "s@x.com", phone: nil,
                   position: "Head coach", schoolId: "s1", createdAt: "", updatedAt: ""),
      videoLinksService: videos,
      templateVariablesService: FilmStubRegistry(),
      contextService: FilmStubContext(),
      schoolsService: MockSchoolsService())
    vm.configureContext(loggedBy: nil, familyUnitId: nil, athleteUserId: "a1")
    await vm.loadVideoLinks()
    await vm.loadResolverInputs()
    vm.selectTemplate(CommunicationTemplate(
      id: "t1", userId: "", name: "New film", type: .email, body: "New film: {{filmLink}}",
      variables: nil, createdAt: "", updatedAt: "", requiredVariables: ["filmLink"]))
    return vm
  }

  func test_newFilm_asksWhichOne_andHoldsSend_evenWithOneSaved() async {
    let vm = await makeVM(films: [Self.film("old", position: 0)])
    vm.seedStarters(isParent: false)
    let row = vm.missingInfoFields.first
    XCTAssertEqual(row?.title, "Which film?")
    XCTAssertEqual(row?.prompt, "Choose a saved film or paste a link. Keep your highlight under 2 minutes.")
    XCTAssertEqual(row?.editor, .film)
    XCTAssertEqual(row?.isRequired, true)
    XCTAssertEqual(vm.blankRequiredFields(isParent: false).map(\.id), ["filmLink"])
    XCTAssertTrue(vm.isSendBlocked)
  }

  func test_chosenFilm_fillsTheMessage_andReleasesSend() async {
    let vm = await makeVM(films: [Self.film("old", position: 0), Self.film("new", position: 1)])
    vm.seedStarters(isParent: false)
    vm.authoredValues["filmLink"] = vm.savedFilms[1].url
    XCTAssertEqual(vm.cleanBody, "New film: https://example.com/new")
    XCTAssertTrue(vm.blankRequiredFields(isParent: false).isEmpty)
    XCTAssertFalse(vm.isSendBlocked)
  }

  func test_noSavedFilms_asksForALink() async {
    let vm = await makeVM(films: [])
    XCTAssertEqual(vm.missingInfoFields.first?.prompt, "Paste a link to the film. Keep your highlight under 2 minutes.")
  }

  func test_label_usesTheTitle_andSaysWhenALinkMayBeBroken() {
    XCTAssertEqual(QuickCommFilmField.label(for: Self.film("a", position: 0, title: "Fall hitting")), "Fall hitting")
    XCTAssertEqual(QuickCommFilmField.label(for: Self.film("a", position: 0, title: " ", health: .broken)),
                   "https://example.com/a (link may be broken)")
  }
}

private struct FilmStubRegistry: TemplateVariablesServicing {
  func fetchRegistry() async throws -> [TemplateVariableDef] {
    [TemplateVariableDef(key: "filmLink", label: "Which film?", category: "authored", sourceType: .authored)]
  }
}

private struct FilmStubContext: TemplateContextProviding {
  func buildContext(coach: Coach, school: School?, athleteUserId: String?,
                    authored: [String: String], now: Date) async -> ResolverContext {
    ResolverContext(tables: [:], prefs: [:], authored: authored, derived: [:], metrics: [], events: [], now: now)
  }
}
