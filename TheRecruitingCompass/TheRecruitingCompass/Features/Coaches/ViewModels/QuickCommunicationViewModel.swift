import Foundation
import OSLog
import SwiftUI

private let logger = Logger(
  subsystem: "com.chrisandrikanich.TheRecruitingCompass",
  category: "QuickCommunicationViewModel"
)

@Observable
@MainActor
final class QuickCommunicationViewModel {

  nonisolated deinit {}
  var templates: [CommunicationTemplate] = []
  private(set) var selectedTemplate: CommunicationTemplate?
  /// Settles wording that depends on the athlete's situation, for the intro and the update.
  private var wording: (([String: String]) -> AssembledMessage.Wording)?
  /// Clearer names for this message's fields than the general ones.
  private var labels: [String: String] = [:]
  /// False when the message is about something that already happened, so past dates belong.
  private var looksAhead = true
  /// Closing questions to start from. Only on a first text or direct message.
  private(set) var closingStarters: [String] = []
  /// The family's other schools, for catching the wrong name in a message. Nil when they
  /// couldn't be loaded.
  private(set) var otherSchools: [String]? = []
  /// The message asks who recruits the athlete's area, so its program note starts blank and an edited
  /// copy still has to say something before the question.
  private(set) var asksAreaCoach = false
  /// The first intro to the saved area coach: the athlete's earlier question to the program doesn't
  /// make it one message too many.
  private(set) var skipsTimingWarning = false
  /// The coach's school. Nil until it loads, and when it couldn't be read.
  private(set) var school: School?
  /// A parent writes in the athlete's name, and never changes the athlete's home location.
  var isParent = false
  /// Off until the athlete ticks it.
  var savesHometown = false
  /// Said once when the hometown couldn't be saved. It never holds the message.
  var hometownNotice: String?
  var channel: SendChannel = .email
  var isLoading = false
  var errorMessage: String?

  /// Set true after a confirmed send is logged. Drives the parent success toast.
  var didLogSend = false
  let writeGate = WriteGate()
  /// Success toast copy for a confirmed, logged send (nil until one is logged).
  var successMessage: String?

  let coach: Coach
  let schoolName: String?

  /// Channel a confirmed send used, so logging picks the matching interaction type.
  /// "dm" is a message the athlete pastes into Instagram. The raw value is what the message log stores.
  enum SendChannel: String { case email, text, dm }

  private let templatesService: any CommunicationTemplatesServicing
  private let interactionsService: any InteractionsManaging
  private let coachesService: any CoachesManaging
  private let videoLinksService: any VideoLinksManaging
  private let templateVariablesService: any TemplateVariablesServicing
  private let contextService: any TemplateContextProviding
  private let schoolsService: any SchoolsManaging
  private let contactWindowService: any ContactWindowServicing
  private let athleteMessagesService: any AthleteMessagesServicing
  private let guardianService: any GuardianManaging
  let preferenceService: any PreferenceManaging
  var loggedBy: String?
  private var familyUnitId: String?
  var athleteUserId: String?
  /// Asked for at each request: the sheet can stay open longer than one token lasts.
  private var accessToken: () async -> String? = { nil }

  // MARK: - Phase 3 send guardrails

  typealias GuardrailChannel = SendChannel
  /// Pre-send guardrail message (block reason or two-step warning); nil when clear.
  var sendWarning: String?
  /// Armed after a two-step warning so the next send tap proceeds.
  private(set) var sendArmed = false

  // MARK: - Phase 2a resolution engine

  /// The global variable registry (loaded once via `loadResolverInputs`).
  private(set) var registry: [TemplateVariableDef] = []
  /// Gathered athlete/coach/school context (built via `loadResolverInputs`).
  private(set) var resolvedContext: ResolverContext?
  /// Global contact-window rules (loaded once via `loadResolverInputs`, fail-open []).
  private(set) var contactWindowRules: [ContactWindowRule] = []
  /// Per-message authored values (empty in 2a; the variables panel writes here in 2b).
  var authoredValues: [String: String] = [:]

  /// User overrides of the resolved subject/body — nil until edited, then they drive
  /// preview + send. Cleared on every `selectTemplate` (fresh template → fresh text).
  var editedSubject: String?
  var editedBody: String?
  var isClosingNudgeDismissed = false
  /// SMS body cap; `.message` sends are hard-gated above this. Raised from 160
  /// (one SMS segment) to 480 (~3 segments) so legitimately long multi-event
  /// templates can send — Messages concatenates multipart texts natively.
  /// NOTE: web still caps at 160 — parity divergence, revisit on web.
  static let textLimit = 480

  /// Cached film-link substitution values, populated by `loadVideoLinks()`. Kept as stored
  /// properties (not fetched inline in `substitutionValues`) since that computed property
  /// must stay synchronous for `filledBody`/`mailtoURL`/`smsURL` call sites.
  private var filmLinksValue: String = ""
  /// The athlete's saved films in their own order, for a message about one of them.
  private(set) var savedFilms: [VideoLink] = []
  /// Nil until they load, so films that couldn't be read aren't called missing.
  private(set) var filmHealth: [VideoLinkHealth]?
  /// Profile details something above the form already asks for, so they aren't listed twice.
  var detailsAskedAbove: Set<String> = []
  private var primaryFilmLinkValue: String = ""

  /// Supply the signed-in user + family context resolved from the environment at the
  /// presentation site (the sheet call sites don't inject the ViewModel). Safe to call
  /// before any send; no-ops nothing already set by `init` for tests.
  func configureContext(loggedBy: String?, familyUnitId: String?,
                        athleteUserId: String? = nil,
                        accessToken: @escaping () async -> String? = { nil }) {
    self.loggedBy = loggedBy
    self.familyUnitId = familyUnitId ?? self.familyUnitId
    self.athleteUserId = athleteUserId
    self.accessToken = accessToken
  }

  /// COPPA-adjacent lock: a self-signed-up 13-17 player can't send outreach — through any
  /// channel (email, text, Instagram) — until their named guardian confirms. Fails open on
  /// any lookup error, matching the rest of this view model's guardrail philosophy (never
  /// block a legit send on a network hiccup). Shared by `evaluateGuardrails` and the
  /// Instagram path, which opens externally before the template/compose flow runs.
  func checkGuardianLock() async -> Bool {
    guard athleteUserId != nil, let token = await accessToken() else { return true }
    if let status = try? await guardianService.fetchStatus(accessToken: token), status.locked {
      sendWarning = String(localized: "Your guardian hasn't confirmed your account yet — outreach is locked until they do.")
      return false
    }
    return true
  }

  /// Pre-send guardrails (1:1 with web `passesSendGuardrails`). Returns true when the send may
  /// proceed. A failed lookup only holds a message with a program note, which could be a repeat.
  func evaluateGuardrails(_ channel: GuardrailChannel) async -> Bool {
    guard let athleteUserId else { return true }
    guard await checkGuardianLock() else { return false }
    let programNote = usedAnswers["programNote"].nonBlankTrimmed
    let check = try? await athleteMessagesService.checkSend(
      SendCheckInput(athleteUserId: athleteUserId, schoolId: coach.schoolId,
                     programNote: programNote, coachId: coach.id,
                     templateSlug: selectedTemplate?.slug),
      accessToken: accessToken())
    if programNote != nil, check == nil || (check?.programNoteChecked == false && check?.programNoteReused != true) {
      sendWarning = String(localized: """
        We couldn't check whether you've sent this reason to another program, so your message \
        hasn't been sent. Try sending again in a moment.
        """)
      return false
    }
    guard let check else {
      sendWarning = nil
      return true
    }
    if check.programNoteReused {
      sendWarning = String(localized: """
        Your reason for reaching out was already sent to another program. Coaches notice \
        reused messages — make it specific to this program before sending.
        """)
      return false
    }
    let sendAnyway = channel == .dm
      ? String(localized: "Tap Copy and open Instagram again to send anyway.")
      : String(localized: "Tap Send again to send anyway.")
    // Answering a coach who just wrote isn't messaging them too often.
    if check.isVerifiedReply != true && !skipsTimingWarning && !sendArmed && (check.recentContact || check.messageCountToSchool >= 2) {
      sendWarning = check.recentContact
        ? String(localized: """
          You last messaged this program \(check.daysSinceLastContact ?? 0) day(s) ago. \
          \(sendAnyway)
          """)
        : String(localized: """
          You've already sent \(check.messageCountToSchool) messages here — consider adding \
          more programs. \(sendAnyway)
          """)
      sendArmed = true
      return false
    }
    sendWarning = nil
    return true
  }

  /// Best-effort API send log on a confirmed send (in addition to the interaction log).
  func logMessageSend(_ channel: GuardrailChannel) async {
    guard let athleteUserId else { return }
    try? await athleteMessagesService.logSend(LogMessageInput(
      athleteUserId: athleteUserId, schoolId: coach.schoolId, coachId: coach.id,
      templateSlug: selectedTemplate?.slug, channel: channel.rawValue,
      programNote: usedAnswers["programNote"], updateHook: usedAnswers["updateHook"],
      subject: channel == .email ? cleanSubject : nil, body: cleanBody),
      accessToken: accessToken())
  }

  /// Loads the athlete's video links (if `athleteUserId` was supplied via `configureContext`)
  /// so `{{film_links}}`/`{{primary_film_link}}` can be filled in `filledBody`. Best-effort:
  /// leaves the values empty (falling back to `[Variable Name]` placeholders) on failure.
  func loadVideoLinks() async {
    guard let athleteUserId else { return }
    do {
      let links = try await videoLinksService.fetchVideoLinks(userId: athleteUserId)
      savedFilms = links
      filmHealth = links.map(\.healthStatus)
      primaryFilmLinkValue = (links.first { $0.healthStatus == .healthy } ?? links.first)?.url ?? ""
      filmLinksValue = links
        .map { "\($0.title ?? $0.url) (\($0.platform.displayName.uppercased())): \($0.url)" }
        .joined(separator: "\n")
    } catch {
      logger.error("Failed to load video links for film-link template variables: \(error.localizedDescription)")
    }
  }

  /// Load the variable registry + gather athlete/coach/school context once (best-effort).
  func loadResolverInputs() async {
    if registry.isEmpty {
      registry = (try? await templateVariablesService.fetchRegistry()) ?? []
    }
    if let familyUnitId {
      school = try? await schoolsService.fetchSchool(id: coach.schoolId, familyUnitId: familyUnitId)
    }
    resolvedContext = await contextService.buildContext(
      coach: coach, school: school, athleteUserId: athleteUserId,
      authored: authoredValues, now: Date())
    if contactWindowRules.isEmpty {
      contactWindowRules = (try? await contactWindowService.fetchRules()) ?? []
    }
    await prefillOutreachNotes()
  }

  func loadOtherSchools() async {
    guard let familyUnitId else { return }
    otherSchools = try? await schoolsService.fetchSchools(familyUnitId: familyUnitId)
      .filter { $0.id != coach.schoolId }.map(\.name)
  }

  /// Saved per-school "why program / why fit" answers, so `persistOutreachNotes` only
  /// writes when the athlete actually changed them.
  private var savedOutreach: SchoolOutreachNotes?

  /// Prefill `{{programNote}}` / `{{fitReason}}` from the school's saved answers when the
  /// athlete hasn't already typed something for this message.
  private func prefillOutreachNotes() async {
    guard let notes = try? await schoolsService.fetchOutreachNotes(id: coach.schoolId) else { return }
    savedOutreach = notes
    // Nil only: an answer the athlete cleared on purpose stays cleared.
    for (key, answer) in savedAnswers where authoredValues[key] == nil { authoredValues[key] = answer }
  }

  private var savedAnswers: [String: String] {
    ["programNote": savedOutreach?.whyProgram, "fitReason": savedOutreach?.fitReason,
     "rosterNeedNote": savedOutreach?.rosterNeedNote]
      .compactMapValues { $0?.isEmpty == false ? $0 : nil }
  }

  /// Only the answers still in this message. Others can be left from an item that was
  /// unticked, be the school's saved reason, or have been edited out. A changed comma
  /// isn't edited out, or it would skip the reuse check.
  private var usedAnswers: [String: String] {
    let used = Set(referencedVariables.map(\.key))
    let values = resolvedValues()
    let body = editedBody.map { TemplateResolver.render($0, values: values).programNoteKey }
    return authoredValues.filter { key, answer in
      used.contains(key) && body?.contains((values[key].nonBlankTrimmed ?? answer).programNoteKey) != false
    }
  }

  /// Persist the athlete's answers back to the school so they prefill next time and show on
  /// school detail. No-op when unchanged or empty. Best-effort — never fails a send.
  func persistOutreachNotes() async {
    func clean(_ s: String?) -> String? {
      let t = s?.trimmingCharacters(in: .whitespacesAndNewlines)
      return (t?.isEmpty == false) ? t : nil
    }
    let answers = usedAnswers
    let updated = SchoolOutreachNotes(whyProgram: clean(answers["programNote"]) ?? savedOutreach?.whyProgram,
                                      fitReason: clean(answers["fitReason"]) ?? savedOutreach?.fitReason,
                                      rosterNeedNote: clean(answers["rosterNeedNote"]) ?? savedOutreach?.rosterNeedNote)
    guard !updated.isEmpty, updated != savedOutreach else { return }
    try? await schoolsService.updateOutreachNotes(
      id: coach.schoolId, changes: updated.changes(from: savedOutreach ?? SchoolOutreachNotes()))
    savedOutreach = updated
  }

  /// Current pre/open window state for this athlete+school (fail-open `.open`).
  var contactWindowState: ContactWindowState { contactWindow?.state ?? .open }

  /// Whether this coach may reply yet; unknown unless a checked rule says so.
  var contactStatus: ContactStatus { contactWindow?.status ?? .unknown }

  var contactWindow: ContactWindowResult? {
    guard let ctx = resolvedContext else { return nil }
    return ContactWindow.evaluate(rules: contactWindowRules, input: ContactWindowInput(
      sport: ctx.derived["sport"],
      division: ctx.tables["schools"]?["division"],
      gender: ctx.prefs["gender"],
      gradYear: ctx.tables["users"]?["graduation_year"].flatMap(Int.init),
      today: Date()))
  }

  /// What the message is filled from: the athlete's details, their answers and its event.
  var messageContext: ResolverContext? {
    guard var ctx = resolvedContext else { return nil }
    ctx.authored = authoredValues
    ctx.setEvent(selectedEvent)
    return ctx
  }

  func resolvedValues() -> [String: String] {
    messageContext.map { TemplateResolver.buildValues(registry: registry, context: $0) } ?? [:]
  }

  /// The selected template with its wording settled for this athlete and coach.
  private var activeTemplate: CommunicationTemplate? {
    guard let template = selectedTemplate, let wording else { return selectedTemplate }
    let settled = AssembledMessage(
      subject: template.subject ?? "", body: template.body, requiredVariables: template.requiredVariables ?? []
    ).settled(wording(resolvedValues()))
    return CommunicationTemplate(
      id: template.id, userId: template.userId, name: template.name, type: template.type, body: settled.body,
      variables: nil, createdAt: template.createdAt, updatedAt: template.updatedAt, subject: settled.subject,
      slug: template.slug, requiredVariables: settled.requiredVariables, isPredefined: template.isPredefined)
  }

  /// Selected template subject with registry variables filled (empty when none/no subject).
  var resolvedSubject: String {
    guard let subject = activeTemplate?.subject, !subject.isEmpty else { return "" }
    return fill(subject)
  }

  /// Selected template body with registry variables filled.
  var resolvedBody: String {
    guard let body = activeTemplate?.body else { return "" }
    return fill(body, requiredKeys: requiredKeys)
  }

  /// Optional phrases are settled here, so their markup never shows in the editor.
  private func fill(_ text: String, requiredKeys: Set<String> = []) -> String {
    let values = resolvedValues()
    return TemplateResolver.render(
      TemplateResolver.applyOptionalSegments(text, values: values, requiredKeys: requiredKeys), values: values)
  }

  /// What the editor shows: the message as the coach would get it, until the athlete edits it.
  var editableSubject: String { editedSubject ?? cleanSubject }
  var editableBody: String { editedBody ?? cleanBody }

  /// Preview/send subject+body after applying any user edit over the resolver output.
  var effectiveSubject: String { editedSubject ?? resolvedSubject }
  var effectiveBody: String { editedBody ?? resolvedBody }

  /// The ONLY keys that block send when unresolved; optional ones are stripped by `renderClean`.
  /// A built-in template lists exactly what it needs. A family's own template has no list, so it
  /// falls back to the details that are usually needed.
  private var requiredKeys: Set<String> {
    let template = activeTemplate
    let general = template?.isPredefined == true ? [] : registry.filter(\.isRequiredDefault).map(\.key)
    return Set(general).union(template?.requiredVariables ?? [])
  }

  /// Subject/body with optional-empty tokens stripped (and label-only lines dropped);
  /// required unresolved tokens remain so they show in preview and gate the send.
  var cleanSubject: String {
    TemplateResolver.renderClean(effectiveSubject, values: resolvedValues(), requiredKeys: requiredKeys)
  }
  var cleanBody: String {
    TemplateResolver.renderClean(effectiveBody, values: resolvedValues(), requiredKeys: requiredKeys)
  }

  /// True when the template asks "why this program / why it fits" but the athlete hasn't
  /// answered — triggers the focused specificity step before preview.
  var needsSpecificityPrompt: Bool {
    referencedVariables.contains {
      ($0.key == "programNote" || $0.key == "fitReason") && !$0.isResolved
    }
  }

  /// True when the template leans on the athlete's stats (`{{metrics}}`/`{{carryingTool}}`)
  /// but none resolve yet — surfaces an "add a metric" nudge in the compose flow.
  var suggestsAddingMetrics: Bool {
    referencedVariables.contains {
      ($0.key == "metrics" || $0.key == "carryingTool") && !$0.isResolved
    }
  }

  // MARK: - Event picker

  /// Id of the event this message is about; nil for none. Cleared with the template.
  private(set) var selectedEventId: String?

  /// Picks the event and moves an edited message over to it. Details typed so far, and the
  /// film, were about the event before, so they go.
  func selectEvent(_ id: String?) {
    guard id != selectedEventId else { return }
    let before = resolvedValues()
    selectedEventId = id
    for key in TemplateComputed.perEventKeys { authoredValues[key] = nil }
    let after = resolvedValues()
    editedSubject = editedSubject.map {
      TemplateResolver.swapEventDetails(
        in: $0, source: activeTemplate?.subject ?? "", before: before, after: after)
    }
    editedBody = editedBody.map {
      TemplateResolver.swapEventDetails(
        in: $0, source: activeTemplate?.body ?? "", before: before, after: after, requiredKeys: requiredKeys)
    }
  }

  private var selectedEvent: EventLite? {
    guard let selectedEventId else { return nil }
    return resolvedContext?.events.first { $0.id == selectedEventId }
  }

  /// True when the template is about one event, so the athlete can pick which.
  var usesEvent: Bool {
    referencedVariables.contains { TemplateComputed.eventDetailKeys.contains($0.key) }
  }

  var eventsFailed: Bool { resolvedContext?.eventsLoaded == false }

  var upcomingEvents: [EventLite] {
    guard let context = resolvedContext else { return [] }
    return TemplateComputed.selectUpcomingEvents(context.events, now: context.now, cap: context.events.count)
  }

  var pastEvents: [EventLite] {
    let upcoming = upcomingEvents
    return (resolvedContext?.events ?? [])
      .filter { !upcoming.contains($0) }
      .sorted { ($0.startDate ?? "") > ($1.startDate ?? "") }
  }

  /// The athlete changed the message, so a picked detail may have no place in it.
  var isReworded: Bool { editedBody != nil }
  var isEdited: Bool { editedSubject != nil || editedBody != nil }

  // MARK: - Unified missing-info step

  /// What the template still needs, plus what was typed for it, required rows first.
  /// Empty when the template resolves fully → the step auto-skips straight to Preview. Once
  /// the athlete rewords the message, only the blanks still in it matter.
  var missingInfoFields: [MissingInfoField] {
    let inMessage = editedBody.map { Set(TemplateResolver.findUnresolved($0)) }
    let rows = missingInfoRows
      .filter { row in
        guard let inMessage else { return true }
        return inMessage.contains(row.id) || (row.id == "metrics" && inMessage.contains("carryingTool"))
      }
      .map { row in
        var row = row
        row.isRequired = requiredKeys.contains(row.id)
        return row
      }
    return rows.filter(\.isRequired) + rows.filter { !$0.isRequired }
  }

  /// Order within each group is fixed here (not first-seen in the text) so the step reads
  /// the same regardless of template authoring.
  private var missingInfoRows: [MissingInfoField] {
    guard selectedTemplate != nil else { return [] }
    var rows: [MissingInfoField] = []

    if shouldPromptQuestionnaire {
      rows.append(.init(id: "questionnaireNote", title: String(localized: "Recruiting questionnaire"),
        prompt: String(localized: "Did you complete \(schoolDisplayName)'s recruiting questionnaire?"),
        editor: .boolean, editableByParent: true))
    }
    if shouldPromptIntendedMajor {
      rows.append(.init(id: "intendedMajor", title: String(localized: "Intended major"),
        prompt: String(localized: "What do you plan to study?"),
        editor: .text(multiline: false), editableByParent: true))
    }

    // A typed answer keeps its row, so it can still be corrected.
    func isOpen(_ ref: ReferencedVariable) -> Bool { !ref.isResolved || authoredValues[ref.key] != nil }
    let authored = referencedVariables.filter { $0.isAuthored && isOpen($0) }
    func authoredRef(_ key: String) -> Bool { authored.contains { $0.key == key } }
    if authoredRef("programNote") {
      rows.append(programNoteRow)
    }
    // No starter text: a claim about a roster has to be the athlete's own.
    if authoredRef("rosterNeedNote") {
      rows.append(.init(id: "rosterNeedNote", title: String(localized: "What do they need at your position?"),
        prompt: MissingInfoField.rosterNeedHelp, editor: .text(multiline: true), editableByParent: false))
    }
    if authoredRef("fitReason") {
      rows.append(.init(id: "fitReason", title: String(localized: "Why does it fit you?"),
        prompt: String(localized: "How do you fit their style, level, or needs?"),
        editor: .text(multiline: true), editableByParent: false))
    }
    if let film = authored.first(where: { $0.key == "filmLink" }) {
      rows.append(.init(id: film.key, title: film.label,
        prompt: savedFilms.isEmpty
          ? String(localized: "Paste a link to the film. \(VideoLink.lengthTip)")
          : String(localized: "Choose a saved film or paste a link. \(VideoLink.lengthTip)"),
        editor: .film, editableByParent: true))
    }
    let shown = ["programNote", "rosterNeedNote", "fitReason", "intendedMajor", "filmLink"]
    for ref in authored where !shown.contains(ref.key) {
      if ref.key == "questionBack", isFirstContact {
        rows.append(closingQuestionRow)
        continue
      }
      rows.append(.init(id: ref.key, title: labels[ref.key] ?? ref.label, prompt: "",
        editor: .text(multiline: false), editableByParent: true))
    }

    for ref in referencedVariables
      where TemplateComputed.eventDetailKeys.contains(ref.key) && isOpen(ref) {
      rows.append(.init(id: ref.key, title: registryLabel(for: ref.key),
        prompt: String(localized: "Go back to choose a saved event, or type it here"),
        editor: .text(multiline: false), editableByParent: true))
    }
    if referencedVariables.contains(where: { $0.key == "eventSchedule" && !$0.isResolved }) {
      rows.append(.init(id: "eventSchedule", title: registryLabel(for: "eventSchedule"),
        prompt: String(localized: "Add an event that hasn't happened yet"),
        editor: .eventsLink, editableByParent: true))
    }
    // Typed here: not every sport has a list to choose from in the profile, and this can hold the send.
    if requiredKeys.contains("position"),
       referencedVariables.contains(where: { $0.key == "position" && isOpen($0) }) {
      rows.append(.init(id: "position", title: registryLabel(for: "position"),
        prompt: String(localized: "Type it here, or save it in your profile to use it every time"),
        editor: .text(multiline: false), editableByParent: true))
    }
    // A saved hometown isn't asked for, and one typed here is used when none is saved.
    for key in Self.hometownKeys where requiredKeys.contains(key)
      && referencedVariables.contains(where: { $0.key == key && isOpen($0) }) {
      rows.append(.init(id: key, title: registryLabel(for: key), prompt: Self.hometownPrompt(key),
        editor: .text(multiline: false), editableByParent: true))
    }
    rows += profileGapRows(label: registryLabel(for:)).filter { gap in !rows.contains { $0.id == gap.id } }
    if suggestsAddingMetrics {
      rows.append(.init(id: "metrics", title: String(localized: "Add a performance metric"),
        prompt: String(localized: "Coaches want to see your numbers."),
        editor: .metricLink, editableByParent: true))
    }
    return rows
  }

  /// Plain name for a variable, never its key.
  func label(for key: String) -> String {
    missingInfoFields.first { $0.id == key }?.title ?? registryLabel(for: key)
  }

  /// The rows build their own titles from this: `label(for:)` reads the rows, so it would never return.
  private func registryLabel(for key: String) -> String {
    let label = registry.first { $0.key == key }?.label ?? ""
    return label.isEmpty ? String(localized: "Missing detail") : label
  }

  /// What still holds the send, in plain words.
  var missingRequiredNames: [String] { unresolvedKeys.map(label(for:)) }

  /// Rows the athlete can answer on this step that still hold the send. A locked or linked
  /// row can't be filled here, so it never traps the user; the preview still holds the send.
  func blankRequiredFields(isParent: Bool) -> [MissingInfoField] {
    let blocking = Set(unresolvedKeys)
    return missingInfoFields.filter { field in
      switch field.editor {
      case .text, .film: break
      case .boolean, .metricLink, .eventsLink, .profile: return false
      }
      return blocking.contains(field.id) && (!isParent || field.editableByParent)
    }
  }

  /// Whether the "Complete your info" step has anything to collect for this template.
  var hasMissingInfo: Bool { !missingInfoFields.isEmpty }

  /// Seed starter text into editors the athlete hasn't touched.
  func seedStarters(isParent: Bool) {
    for field in missingInfoFields {
      guard let prefill = field.prefill, authoredValues[field.id] == nil,
            !isParent || field.editableByParent else { continue }
      authoredValues[field.id] = prefill
    }
  }

  /// True while a row's editor still holds its unedited starter text.
  func isUneditedStarter(_ field: MissingInfoField) -> Bool {
    guard field.flag != nil, let prefill = field.prefill else { return false }
    let current = (authoredValues[field.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    return current == prefill
  }

  // MARK: - Intended major

  /// What the athlete types on the form; saved to their profile on Continue.
  var intendedMajorDraft = ""

  /// True when the template references `{{intendedMajor}}` and it's unset.
  var shouldPromptIntendedMajor: Bool {
    referencedVariables.contains { $0.key == "intendedMajor" && !$0.isResolved }
  }

  /// Save the typed major to the athlete's player prefs (fetch-modify-save so other
  /// prefs are preserved), then re-resolve so `{{intendedMajor}}` fills in.
  func saveIntendedMajor() async {
    let major = intendedMajorDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !major.isEmpty else { return }
    do {
      var details: PlayerDetails =
        (try await preferenceService.fetchPreferences(category: .player, userId: athleteUserId))
        ?? PlayerDetails()
      details.intendedMajor = major
      _ = try await preferenceService.savePreferences(category: .player, userId: athleteUserId, data: details)
      await loadResolverInputs()
    } catch {
      logger.error("Failed to save intended major: \(error.localizedDescription)")
    }
  }

  // MARK: - Questionnaire

  /// True when the selected template references `{{questionnaireNote}}`, and the
  /// school's questionnaire is not yet marked complete.
  /// `questionnaireNote` is a computed scalar (no registry def), so it never appears in
  /// `referencedVariables` — detect it off the raw template body instead.
  var shouldPromptQuestionnaire: Bool {
    guard let body = activeTemplate?.body,
          body.contains("{{questionnaireNote}}") else { return false }
    return resolvedContext?.tables["schools"]?["questionnaire_completed"] != "true"
  }

  /// Athlete confirmed completion — persist the flag (reuse the school-detail path) and
  /// re-resolve so `{{questionnaireNote}}` fills the completion sentence.
  func confirmQuestionnaireCompleted() async {
    guard await !writeGate.blocksWrite() else { return }
    do {
      try await schoolsService.updateQuestionnaireCompleted(id: coach.schoolId, completed: true)
      await loadResolverInputs()
    } catch {
      logger.error("Failed to set questionnaire_completed: \(error.localizedDescription)")
    }
  }

  /// The selected template's referenced variables (authored/resolved-tagged) for the panel.
  var referencedVariables: [ReferencedVariable] {
    guard let template = activeTemplate else { return [] }
    return TemplateVariableExtractor.referenced(
      subject: template.subject, body: template.body,
      registry: registry, resolvedValues: resolvedValues())
  }

  /// Two-way binding into `authoredValues` for a panel input.
  func authoredBinding(for key: String) -> Binding<String> {
    Binding(get: { [weak self] in self?.authoredValues[key] ?? "" },
            set: { [weak self] in self?.authoredValues[key] = $0 })
  }

  /// True when the SENT body is longer than its channel allows.
  var textBodyOverLimit: Bool { textOverLimitCount > 0 }

  /// How many characters the body runs over the cap (0 when within limit).
  var textOverLimitCount: Int { bodyLimit.map { max(0, cleanBody.count - $0) } ?? 0 }

  /// The body used for send/preview: cleaned resolver output (optional-empty tokens/lines
  /// removed) when the registry is active, else the legacy 4-var fill.
  var messageBody: String {
    registry.isEmpty && editedBody == nil ? filledBody : cleanBody
  }

  /// REQUIRED tokens still unresolved in the cleaned subject+body (deduped). After
  /// `renderClean`, optional tokens are already stripped, so only required ones can remain.
  var unresolvedKeys: [String] {
    guard !registry.isEmpty, selectedTemplate != nil else { return [] }
    return TemplateResolver.findUnresolved(cleanSubject + "\n" + cleanBody)
  }

  /// True when required tokens remain or a text body is over the cap — blocks send.
  var isSendBlocked: Bool {
    !unresolvedKeys.isEmpty || textBodyOverLimit || preSendIssues.contains { $0.severity == .block }
  }

  /// What to look at before sending. Blanks have their own notice, with a way back to fill them in.
  var preSendIssues: [PreSendIssue] {
    let covered = (unresolvedKeys.isEmpty ? [] : ["placeholder", "noteMissing"])
      + (closingNudge == nil ? [] : ["noClosingQuestion"])
    return (preSendCheck.issues + firstContactIssues).filter { !covered.contains($0.kind) } + bareQuestionIssues
  }

  private var preSendCheck: PreSendCheck {
    let keys = Set(referencedVariables.map(\.key))
    let values = resolvedValues()
    let events = resolvedContext?.events ?? []
    let known = ["playerName", "highSchool", "hometownCity", "hsCoachName", "referrerName", "eventName", "eventLocation"]
    let filmKey = ["filmLink", "videoLink"].first(where: keys.contains)
    let filmURL = filmKey.flatMap { values[$0] } ?? ""
    return PreSendCheck(
      subject: channel == .email ? cleanSubject : "", body: cleanBody, today: LocalDateString.today(),
      coachLastName: coach.lastName, schoolName: schoolName ?? values["schoolName"] ?? "", otherSchools: otherSchools,
      knownNames: [coach.firstName, coach.lastName, coach.fullName] + known.compactMap { values[$0] }
        + events.flatMap { [$0.name, $0.location].compactMap { $0 } },
      // Reworded, the reason can be anywhere in the message.
      note: keys.contains("programNote")
        ? .init(text: isReworded ? cleanBody : authoredValues["programNote"] ?? "", starter: MissingInfoField.programNoteStarter)
        : nil,
      film: filmKey == nil
        ? nil : .init(url: filmURL, isBroken: savedFilms.first { $0.url == filmURL }?.healthStatus == .broken),
      looksAhead: looksAhead,
      notes: authoredValues.filter { !TemplateComputed.eventDetailKeys.contains($0.key) }.map(\.value))
  }

  var recipientLine: String {
    "\(coach.fullName) – \(coach.role.displayName)"
  }

  /// School name for prompts, falling back to a generic phrase when unknown.
  var schoolDisplayName: String {
    let name = schoolName?.trimmingCharacters(in: .whitespaces)
    return (name?.isEmpty == false) ? name! : String(localized: "this program")
  }

  /// Body with template variables substituted for this coach/school. Uses selected template or empty.
  var filledBody: String {
    guard let template = selectedTemplate else { return "" }
    return template.bodyFilled(with: substitutionValues)
  }

  /// Values available in this context (coach and school). Omit keys when value is nil or empty so template falls back to [Variable Name].
  private var substitutionValues: [String: String] {
    var result: [String: String] = ["coach_name": coach.fullName]
    if let name = schoolName, !name.trimmingCharacters(in: .whitespaces).isEmpty {
      result["school_name"] = name
    }
    result["film_links"] = filmLinksValue
    result["primary_film_link"] = primaryFilmLinkValue
    return result
  }

  init(
    coach: Coach,
    schoolName: String? = nil,
    templatesService: (any CommunicationTemplatesServicing)? = nil,
    interactionsService: (any InteractionsManaging)? = nil,
    coachesService: (any CoachesManaging)? = nil,
    videoLinksService: (any VideoLinksManaging)? = nil,
    templateVariablesService: (any TemplateVariablesServicing)? = nil,
    contextService: (any TemplateContextProviding)? = nil,
    schoolsService: (any SchoolsManaging)? = nil,
    contactWindowService: (any ContactWindowServicing)? = nil,
    athleteMessagesService: (any AthleteMessagesServicing)? = nil,
    guardianService: (any GuardianManaging)? = nil,
    preferenceService: (any PreferenceManaging)? = nil,
    loggedBy: String? = nil,
    familyUnitId: String? = nil
  ) {
    self.coach = coach
    self.schoolName = schoolName
    self.templatesService = templatesService ?? CommunicationTemplatesServiceImpl()
    self.interactionsService = interactionsService ?? InteractionsServiceImpl(supabaseManager: .shared)
    self.coachesService = coachesService ?? CoachesServiceImpl(supabaseManager: .shared)
    self.videoLinksService = videoLinksService ?? VideoLinksServiceImpl()
    self.templateVariablesService = templateVariablesService ?? TemplateVariablesServiceImpl()
    self.contextService = contextService ?? TemplateContextService()
    self.schoolsService = schoolsService ?? SchoolsServiceImpl(supabaseManager: .shared)
    self.contactWindowService = contactWindowService ?? ContactWindowServiceImpl()
    self.athleteMessagesService = athleteMessagesService ?? AthleteMessagesServiceImpl()
    self.guardianService = guardianService ?? GuardianServiceImpl()
    self.preferenceService = preferenceService ?? PreferenceServiceImpl(supabaseManager: .shared)
    self.loggedBy = loggedBy
    self.familyUnitId = familyUnitId
  }

  func loadTemplates() async {
    isLoading = true
    errorMessage = nil
    defer { isLoading = false }

    do {
      templates = try await templatesService.fetchTemplates()
      logger.info("Loaded \(self.templates.count) templates for quick communication")
    } catch {
      guard !Task.isCancelled else { return }
      logger.error("Failed to load templates: \(error.localizedDescription)")
      errorMessage = "Failed to load templates. Please try again."
    }
  }

  /// Start a message, or a blank one with `nil`. Nothing carries over from the one before
  /// except the `answers` and event passed in.
  func selectTemplate(
    _ template: CommunicationTemplate?, channel: SendChannel? = nil,
    wording: (([String: String]) -> AssembledMessage.Wording)? = nil, labels: [String: String] = [:],
    looksAhead: Bool = true, closingStarters: [String] = [], answers: [String: String]? = nil,
    eventId: String? = nil, asksAreaCoach: Bool = false, skipsTimingWarning: Bool = false) {
    selectedTemplate = template
    self.channel = channel ?? (template?.type == .message ? .text : .email)
    self.wording = wording
    self.labels = labels
    self.looksAhead = looksAhead
    self.closingStarters = closingStarters
    // An answer cleared on purpose is "", so it still wins over the saved one.
    authoredValues = (template == nil ? [:] : savedAnswers).merging(answers ?? [:]) { _, given in given }
    self.asksAreaCoach = asksAreaCoach
    self.skipsTimingWarning = skipsTimingWarning
    // An intro sent with the starter unedited saved it as the reason.
    if asksAreaCoach && authoredValues["programNote"] == MissingInfoField.programNoteStarter {
      authoredValues["programNote"] = ""
    }
    hometownNotice = nil
    editedSubject = nil
    editedBody = nil
    isClosingNudgeDismissed = false
    selectedEventId = eventId
    sendWarning = nil
    sendArmed = false
    guard answers == nil else { return }
    questionnaireMarkedCompleted = false
    intendedMajorDraft = ""
    savesHometown = false
  }

  /// Toggled by the questionnaire row on the unified step; `commitMissingInfo` persists
  /// completion when true, otherwise the optional token is stripped from the sent message.
  var questionnaireMarkedCompleted = false

  /// Two-way text binding for a missing-info row: the prefs-backed major writes the draft,
  /// every other (authored) key writes straight into `authoredValues`.
  func missingInfoBinding(for field: MissingInfoField) -> Binding<String> {
    guard field.id == "intendedMajor" else { return authoredBinding(for: field.id) }
    return Binding(get: { [weak self] in self?.intendedMajorDraft ?? "" },
                   set: { [weak self] in self?.intendedMajorDraft = $0 })
  }

  /// Persist the answers that live outside the in-memory authored map — the intended major
  /// (player prefs) and the questionnaire flag (schools) — then re-resolve so preview reflects
  /// everything. Authored vars already flow through `authoredValues`, so they need no persist.
  /// Always safe to call: no-ops the fields the current template didn't ask for.
  func commitMissingInfo() async {
    if shouldPromptQuestionnaire, questionnaireMarkedCompleted { await confirmQuestionnaireCompleted() }
    if shouldPromptIntendedMajor { await saveIntendedMajor() }
    await saveHometownIfAsked()
    await loadResolverInputs()
  }

  /// Maximum body length for mailto/sms URLs. Launch Services fails (-10814) when URLs exceed system limits.
  private static let maxURLBodyLength = 1500

  /// URL to open Mail with pre-filled recipient and optional body. Returns nil if coach has no email.
  /// Body is truncated if it exceeds system URL length limits (Launch Services -10814).
  func mailtoURL() -> URL? {
    guard let email = coach.email?.trimmingCharacters(in: .whitespaces), !email.isEmpty else { return nil }
    var components = URLComponents(string: "mailto:\(email)")
    var items: [URLQueryItem] = []
    if !cleanSubject.isEmpty { items.append(URLQueryItem(name: "subject", value: cleanSubject)) }
    if !messageBody.isEmpty { items.append(URLQueryItem(name: "body", value: truncateBodyForURL(messageBody))) }
    if !items.isEmpty { components?.queryItems = items }
    return components?.url
  }

  /// URL to open Messages with optional body. Returns nil if coach has no phone.
  /// Body is truncated if it exceeds system URL length limits.
  func smsURL() -> URL? {
    guard let phone = coach.phone else { return nil }
    let cleaned = phone.filter { $0.isNumber || $0 == "+" }
    guard !cleaned.isEmpty else { return nil }
    var components = URLComponents(string: "sms:\(cleaned)")
    if !messageBody.isEmpty {
      let body = truncateBodyForURL(messageBody)
      components?.queryItems = [URLQueryItem(name: "body", value: body)]
    }
    return components?.url
  }

  private func truncateBodyForURL(_ body: String) -> String {
    if body.count <= Self.maxURLBodyLength { return body }
    let trimmed = String(body.prefix(Self.maxURLBodyLength - 30))
    return trimmed.trimmingCharacters(in: .whitespacesAndNewlines) + "\n\n[Message truncated — full text in app]"
  }

  // MARK: - Send logging

  /// Log an outbound interaction for a message the in-app composer confirmed as `.sent`.
  /// Call ONLY on a confirmed send — never on `.cancelled`/`.saved`/`.failed` or the no-account
  /// fallback, so the app never records a message that wasn't actually sent.
  func logSend(_ channel: SendChannel) async {
    await persistOutreachNotes()  // save the athlete's why-program / why-fit answers to the school
    guard let loggedBy, let familyUnitId else {
      logger.error("Cannot log sent interaction: missing user or family context")
      errorMessage = String(localized: "Message sent, but logging it failed.")
      return
    }

    do {
      let request = try InteractionCreateRequest(
        schoolId: coach.schoolId,
        coachId: coach.id,
        eventId: selectedEventId,
        type: channel.interactionType,
        direction: .outbound,
        occurredAt: Date(),
        subject: selectedTemplate?.name,
        content: messageBody.isEmpty ? nil : messageBody,
        sentiment: nil,
        loggedBy: loggedBy,
        familyUnitId: familyUnitId
      )
      _ = try await interactionsService.createInteraction(request)
      await updateLastContactDate()

      await InMemoryCache.shared.remove(forKey: ListCacheKeys.interactionsForFamily(familyUnitId: request.familyUnitId))
      await InMemoryCache.shared.remove(forKey: ListCacheKeys.interactionsForAthlete(userId: loggedBy))

      successMessage = Self.loggedMessage(channel, coachName: coach.fullName)
      didLogSend = true
      logger.info("Logged \(channel.rawValue) send to coach \(self.coach.id, privacy: .public)")
    } catch {
      logger.error("Failed to log sent interaction: \(error.localizedDescription)")
      errorMessage = String(localized: "Message sent, but logging it failed.")
    }
  }

  /// Best-effort log for an Instagram DM. Instagram opens externally, so the app can't
  /// confirm a message was actually sent — logged on tap, mirroring the mailto/sms model.
  /// No subject/content: the app only knows the coach's profile was opened to DM.
  func logInstagramDM() async {
    guard let loggedBy, let familyUnitId else {
      logger.error("Cannot log Instagram DM: missing user or family context")
      errorMessage = String(localized: "Opened Instagram, but logging it failed.")
      return
    }

    do {
      let request = try InteractionCreateRequest(
        schoolId: coach.schoolId,
        coachId: coach.id,
        type: .directMessage,
        direction: .outbound,
        occurredAt: Date(),
        subject: nil,
        content: nil,
        sentiment: nil,
        loggedBy: loggedBy,
        familyUnitId: familyUnitId
      )
      _ = try await interactionsService.createInteraction(request)
      await updateLastContactDate()

      await InMemoryCache.shared.remove(forKey: ListCacheKeys.interactionsForFamily(familyUnitId: request.familyUnitId))
      await InMemoryCache.shared.remove(forKey: ListCacheKeys.interactionsForAthlete(userId: loggedBy))

      successMessage = String(localized: "Logged Instagram DM to Coach \(coach.fullName).")
      didLogSend = true
      logger.info("Logged Instagram DM to coach \(self.coach.id, privacy: .public)")
    } catch {
      logger.error("Failed to log Instagram DM: \(error.localizedDescription)")
      errorMessage = String(localized: "Opened Instagram, but logging it failed.")
    }
  }

  /// Stamp the coach's `last_contact_date` (parity with web; no DB trigger sets it).
  /// A failure here does not fail the send-log — the interaction row is the source of truth.
  private func updateLastContactDate() async {
    do {
      let iso = ISO8601DateFormatter().string(from: Date())
      _ = try await coachesService.updateCoach(id: coach.id, updates: CoachUpdateRequest(lastContactDate: iso))
    } catch {
      logger.error("Failed to update last_contact_date: \(error.localizedDescription)")
    }
  }

}
