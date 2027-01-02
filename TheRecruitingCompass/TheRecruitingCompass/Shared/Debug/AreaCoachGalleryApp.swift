#if DEBUG
import SwiftUI

/// Debug-only launch target (`--area-coach-gallery <scenario>`): the real message sheet, school card and coach
/// page over a made-up athlete, school and coach, so UI tests see the area coach screens without signing in.
/// Compiled out of Release.
struct AreaCoachGalleryApp: App {
  var body: some Scene {
    WindowGroup { AreaCoachGalleryView() }
  }
}

private struct AreaCoachGalleryView: View {
  private let scenario: String
  @State private var goals: MessageGoalsViewModel
  @State private var model: AreaCoachViewModel
  @State private var school: School
  @State private var writeGate: WriteGate

  init() {
    let scenario = LaunchEnvironment.areaCoachGalleryScenario(arguments: ProcessInfo.processInfo.arguments) ?? ""
    self.scenario = scenario
    Self.signIn(asParent: scenario == "message-parent")

    let store = GalleryStore(failsLocationSave: scenario == "message-save-fails")
    let writeGate = WriteGate()
    if scenario == "card-read-only" { writeGate.isReadOnly = { true } }
    let schools = GallerySchools(store: store)
    let coaches = GalleryCoaches()
    let contactService = SchoolContactService(hasRow: { _, _ in false })
    let composer = QuickCommunicationViewModel(
      coach: Self.coach, schoolName: "Lakeshore University", templatesService: GalleryMessages(),
      videoLinksService: GalleryNoFilms(), templateVariablesService: GalleryVariables(),
      contextService: GalleryContext(store: store), schoolsService: schools,
      contactWindowService: ContactWindowServiceImpl(fetch: { [Self.rule] }), preferenceService: store,
      familyUnitId: "f1")
    let now = DateFormatting.parseDateOnly("2026-12-31") ?? .now
    _goals = State(initialValue: MessageGoalsViewModel(
      composer: composer, templatesService: GalleryMessages(), coachesService: coaches,
      contactService: contactService, now: { now }))
    _model = State(initialValue: AreaCoachViewModel(
      writeGate: writeGate, schoolsService: schools, coachesService: coaches, contactService: contactService,
      familyUnitId: { "f1" }))
    _school = State(initialValue: GallerySchools.school(nil))
    _writeGate = State(initialValue: writeGate)
  }

  var body: some View {
    screen
      .environment(AuthManager.shared)
      .environment(FamilyManager.shared)
      .environment(NuxProgressManager.shared)
  }

  @ViewBuilder
  private var screen: some View {
    switch scenario {
    case "card", "card-read-only":
      NavigationStack {
        ScrollView {
          AreaCoachCard(
            school: school, coaches: [Self.coach], isLoadingCoaches: false, model: model, familyUnitId: "f1",
            userId: "a1", onChanged: { updated, _ in school = updated }, onRetryCoaches: {}, onOpenCoach: { _ in }, onAddCoach: {},
            onMessage: { _ in })
          .padding()
        }
        .writeGated(by: writeGate)
      }
    case "coach":
      NavigationStack {
        CoachDetailView(
          coachId: Self.coach.id, allCoaches: [Self.coach], allSchools: [school], areaCoachViewModel: model)
      }
    default:
      QuickCommunicationView(
        context: QuickCommunicationContext(coach: Self.coach, schoolName: "Lakeshore University"), goals: goals)
    }
  }

  private static let coach = Coach(
    id: "c1", firstName: "Jordan", lastName: "Delgado", email: "coach@example.edu", phone: nil,
    position: "Head coach", schoolId: "s1", createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z")

  /// Made up for the tests, not an NCAA rule.
  private static var rule: ContactWindowRule {
    var rule = ContactWindowRule(
      sport: "baseball", division: "D1", ruleKind: "date_before_grade", reference: "junior", windowDate: "Aug 1",
      notes: nil)
    rule.sourceUrl = "https://rules.example/d1"
    rule.lastVerifiedOn = "2026-12-01"
    return rule
  }

  private static func signIn(asParent: Bool) {
    func member(_ id: String, _ role: String) -> FamilyMember {
      FamilyMember(id: id, userId: id, familyUnitId: "f1", role: role, addedAt: nil, user: nil)
    }
    let athlete = member("a1", "player")
    let current = asParent ? member("p1", "parent") : athlete
    AuthManager.shared.user = User(
      id: current.userId, email: "demo@example.com", emailConfirmedAt: nil, createdAt: "", updatedAt: "",
      role: asParent ? .parent : .player)
    FamilyManager.shared.currentMember = current
    FamilyManager.shared.familyMembers = [athlete]
    FamilyManager.shared.selectedAthleteId = athlete.id
  }
}

/// The saved home location and school row, as the backend would hold them.
private final class GalleryStore: PreferenceManaging, @unchecked Sendable {
  private let lock = NSLock()
  private var location: HomeLocation?
  private var areaCoach: SavedAreaCoach?
  private let failsLocationSave: Bool

  init(failsLocationSave: Bool) {
    self.failsLocationSave = failsLocationSave
  }

  var home: HomeLocation? { lock.withLock { location } }
  var saved: SavedAreaCoach? {
    get { lock.withLock { areaCoach } }
    set { lock.withLock { areaCoach = newValue } }
  }

  func fetchPreferences<T: Codable>(category: PreferenceCategory, userId: String?) async throws -> T? {
    category == .location ? home as? T : nil
  }

  func savePreferences<T: Codable>(category: PreferenceCategory, userId: String?, data: T) async throws -> T {
    if failsLocationSave { throw URLError(.notConnectedToInternet) }
    if let home = data as? HomeLocation { lock.withLock { location = home } }
    return data
  }

  func deletePreferences(category: PreferenceCategory) async throws {}
}

private struct GalleryMessages: CommunicationTemplatesServicing {
  func fetchTemplates() async throws -> [CommunicationTemplate] {
    [CommunicationTemplate(
      id: "event-showcase", userId: "", name: "Showcase", type: .email, body: "See me play.", variables: nil,
      createdAt: "", updatedAt: "", slug: "event-showcase", requiredVariables: [], isPredefined: true)]
  }

  func fetchAssembledMessages() async throws -> [String: AssembledMessage] {
    let intro = AssembledMessage(
      subject: "{{playerName}}", body: "Coach Delgado,\n\n{{programNote}}\n\nThank you.",
      requiredVariables: ["programNote"])
    return [
      "intro": intro,
      "update": AssembledMessage(subject: "{{playerName}}", body: "News.", requiredVariables: []),
      "area-coach": AssembledMessage(
        subject: "[[gradYear|{{gradYear}} ]]recruit[[hometownCity| from {{hometownCity}}]]: quick question",
        body: "Coach Delgado,\n\n{{programNote}}\n\n"
          + "[[askArea|Who on your staff recruits {{hometownCity}}, {{hometownState}}?]]"
          + "[[askStaff|Who on your staff is the best contact?]]\n\nThank you for your help.\n\n{{playerName}}",
        requiredVariables: ["programNote"])
    ]
  }

  func createTemplate(formData: TemplateFormData) async throws -> CommunicationTemplate {
    throw URLError(.unsupportedURL)
  }
  func updateTemplate(id: String, formData: TemplateFormData) async throws -> CommunicationTemplate {
    throw URLError(.unsupportedURL)
  }
  func deleteTemplate(id: String) async throws {}
}

private struct GalleryVariables: TemplateVariablesServicing {
  func fetchRegistry() async throws -> [TemplateVariableDef] {
    func column(_ key: String, _ label: String, _ path: String) -> TemplateVariableDef {
      TemplateVariableDef(key: key, label: label, category: "player", sourceType: .column, sourcePath: path)
    }
    return [
      column("playerName", "Name", "column:users.full_name"),
      column("gradYear", "Class year", "column:users.graduation_year"),
      column("hometownCity", "Hometown city", "pref:location.city"),
      column("hometownState", "Hometown state", "pref:location.state"),
      TemplateVariableDef(key: "programNote", label: "Program note", category: "authored", sourceType: .authored)
    ]
  }
}

private struct GalleryContext: TemplateContextProviding {
  let store: GalleryStore

  func buildContext(coach: Coach, school: School?, athleteUserId: String?,
                    authored: [String: String], now: Date) async -> ResolverContext {
    let home = ["city": store.home?.city, "state": store.home?.state].compactMapValues { $0 }
    return ResolverContext(
      tables: ["users": ["full_name": "Sam Rivera", "graduation_year": "2029"], "schools": ["division": "D1"]],
      prefs: [:], locationPrefs: home, authored: authored, derived: ["sport": "Baseball"], metrics: [], events: [],
      now: now)
  }
}

private struct GalleryNoFilms: VideoLinksManaging {
  func fetchVideoLinks(userId: String) async throws -> [VideoLink] { [] }
  func hasVideoLink(userId: String) async throws -> Bool { false }
  func createVideoLink(_ request: VideoLinkCreateRequest) async throws -> VideoLink { throw URLError(.badURL) }
  func updateVideoLink(id: String, userId: String, _ request: VideoLinkUpdateRequest) async throws -> VideoLink {
    throw URLError(.badURL)
  }
  func deleteVideoLink(id: String, userId: String) async throws {}
}

private struct GalleryCoaches: CoachesManaging {
  func fetchSchools(familyUnitId: String) async throws -> [School] { [] }
  func fetchCoaches(schoolIds: [String]) async throws -> [Coach] { [] }
  func fetchCoach(id: String) async throws -> Coach { throw URLError(.badURL) }
  func createCoach(request: CoachCreateRequest) async throws -> Coach { throw URLError(.badURL) }
  func updateCoach(id: String, updates: CoachUpdateRequest) async throws -> Coach { throw URLError(.badURL) }
  func fetchInteractions(coachId: String, limit: Int) async throws -> [Interaction] { [] }
  func fetchInteractions(schoolId: String, limit: Int) async throws -> [Interaction] { [] }
  func deleteCoach(id: String) async throws {}
  func cascadeDeleteCoach(id: String) async throws -> DeleteResult { throw URLError(.badURL) }
}

private struct GallerySchools: SchoolsRepository {
  let store: GalleryStore

  static func school(_ saved: SavedAreaCoach?) -> School {
    School(
      id: "s1", userId: "a1", name: "Lakeshore University", location: nil, city: nil, state: nil, division: "D1",
      conference: nil, ranking: nil, isFavorite: false, website: "https://lakeshore.example", faviconUrl: nil,
      twitterHandle: nil, instagramHandle: nil, ncaaId: nil, status: "interested", statusChangedAt: nil, notes: nil,
      pros: [], cons: [], offerDetails: nil, academicInfo: nil, amenities: nil, coachingPhilosophy: nil,
      coachingStyle: nil, recruitingApproach: nil, communicationStyle: nil, successMetrics: nil, familyUnitId: "f1",
      createdBy: nil, updatedBy: nil, createdAt: "", updatedAt: "", areaCoachId: saved?.coachId,
      areaCoachSource: saved?.source?.rawValue, areaCoachConfirmedOn: saved?.confirmedOn)
  }

  private var refused: URLError { URLError(.unsupportedURL) }

  func fetchSchool(id: String, familyUnitId: String) async throws -> School { Self.school(store.saved) }
  func updateAreaCoach(id: String, coach: SavedAreaCoach?) async throws -> School {
    store.saved = coach
    return Self.school(coach)
  }
  func fetchSchools(familyUnitId: String) async throws -> [School] { [Self.school(store.saved)] }
  func fetchOutreachNotes(id: String) async throws -> SchoolOutreachNotes {
    SchoolOutreachNotes(whyProgram: nil, fitReason: nil)
  }
  func updateOutreachNotes(id: String, changes: [String: String?]) async throws {}

  func createSchool(request: SchoolCreateRequest) async throws -> School { throw refused }
  func deleteSchool(id: String) async throws { throw refused }
  func cascadeDeleteSchool(id: String) async throws -> DeleteResult { throw refused }
  func toggleFavorite(id: String, isFavorite: Bool) async throws { throw refused }
  func updateStatus(
    id: String, newStatus: SchoolStatus, previousStatus: SchoolStatus, userId: String
  ) async throws -> School { throw refused }
  func fetchStatusHistory(schoolId: String) async throws -> [SchoolStatusHistory] { [] }
  func reactivateSchool(id: String, familyUnitId: String, userId: String) async throws -> School { throw refused }
  func updateNotes(id: String, notes: String) async throws -> School { throw refused }
  func updateQuestionnaireCompleted(id: String, completed: Bool) async throws { throw refused }
  func addPro(id: String, familyUnitId: String, text: String) async throws -> School { throw refused }
  func removePro(id: String, familyUnitId: String, index: Int) async throws -> School { throw refused }
  func addCon(id: String, familyUnitId: String, text: String) async throws -> School { throw refused }
  func removeCon(id: String, familyUnitId: String, index: Int) async throws -> School { throw refused }
  func updateBasicInfo(
    id: String, info: EditableBasicInfo, existingAcademicInfo: AcademicInfo?
  ) async throws -> School { throw refused }
  func mergeCollegeData(id: String, data: CollegeDataResult) async throws -> School { throw refused }
  func updateCoachingPhilosophy(id: String, philosophy: EditableCoachingPhilosophy) async throws -> School {
    throw refused
  }
}
#endif
