import XCTest
@testable import TheRecruitingCompass

@MainActor
final class QuickCommunicationWindowTests: XCTestCase {
  nonisolated deinit {}

  private func coach() -> Coach {
    Coach(id: "c1", firstName: "Sam", lastName: "Smith", email: "s@x.com", phone: "555",
          position: "HC", schoolId: "s1", createdAt: "", updatedAt: "")
  }

  private func makeVM(division: String?, gradYear: String?, rules: [ContactWindowRule]) async
    -> QuickCommunicationViewModel {
    let v = QuickCommunicationViewModel(
      coach: coach(), schoolName: nil,
      templatesService: WindowStubTemplates(),
      templateVariablesService: WindowStubRegistry(),
      contextService: WindowStubContext(division: division, gradYear: gradYear, sport: "baseball"),
      contactWindowService: MockContactWindowService(rules: rules))
    await v.loadResolverInputs()
    return v
  }

  func test_openState() async {
    let v = await makeVM(division: "D3", gradYear: "2027",
      rules: [ContactWindowRule(sport: "*", division: "D3", ruleKind: "unrestricted",
                                reference: nil, windowDate: nil, notes: nil)])
    XCTAssertEqual(v.contactWindowState, .open)
  }

  func test_preState() async {
    let v = await makeVM(division: "D1", gradYear: "2030",
      rules: [ContactWindowRule(sport: "baseball", division: "D1", ruleKind: "date_before_grade",
                                reference: "junior", windowDate: "Aug 1", notes: nil,
                                sourceUrl: "https://example.com/rule.pdf", lastVerifiedOn: "2026-12-30")])
    XCTAssertEqual(v.contactWindowState, .pre)
    v.editedBody = "New film is up. Let me know if you're interested."
    XCTAssertEqual(
      v.closingNudge?.options.map(\.question),
      ["When you're able to reply, what would you want to see from me?"])
  }

  func test_missingContext_failsOpen() async {
    let v = await makeVM(division: nil, gradYear: nil, rules: [])
    XCTAssertEqual(v.contactWindowState, .open)
  }
}

private struct WindowStubTemplates: CommunicationTemplatesServicing {
  func fetchTemplates() async throws -> [CommunicationTemplate] { [] }
  func fetchAssembledMessages() async throws -> [String: AssembledMessage] { [:] }
  func createTemplate(formData: TemplateFormData) async throws -> CommunicationTemplate { fatalError() }
  func updateTemplate(id: String, formData: TemplateFormData) async throws -> CommunicationTemplate { fatalError() }
  func deleteTemplate(id: String) async throws {}
}
private struct WindowStubRegistry: TemplateVariablesServicing {
  func fetchRegistry() async throws -> [TemplateVariableDef] { [] }
}
private struct WindowStubContext: TemplateContextProviding {
  let division: String?; let gradYear: String?; let sport: String
  func buildContext(coach: Coach, school: School?, athleteUserId: String?,
                    authored: [String: String], now: Date) async -> ResolverContext {
    var tables: [String: [String: String]] = [:]
    if let division { tables["schools"] = ["division": division] }
    if let gradYear { tables["users"] = ["graduation_year": gradYear] }
    return ResolverContext(tables: tables, prefs: [:], authored: authored,
                           derived: ["sport": sport], metrics: [], events: [], now: now)
  }
}
