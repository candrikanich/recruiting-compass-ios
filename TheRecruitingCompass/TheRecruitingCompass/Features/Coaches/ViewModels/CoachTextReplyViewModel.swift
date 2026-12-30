import Foundation
import OSLog

private let logger = Logger(
  subsystem: "com.chrisandrikanich.TheRecruitingCompass",
  category: "CoachTextReplyViewModel"
)

/// "A coach texted me": what the coach said, the blanks only the athlete can fill, and the reply.
/// `composer` holds the message itself, so a reply follows the same send rules as every other one.
@Observable
@MainActor
final class CoachTextReplyViewModel {
  nonisolated deinit {}

  /// What the coach's text said.
  enum Said: String, CaseIterable {
    case interest, question, call, invite
  }

  enum Field: String, CaseIterable {
    case answerTheirQuestion, eventName, programDetail, questionBack

    /// These have to be the athlete's own words, so a parent can read them but not write them.
    var isAthleteOnly: Bool { self == .answerTheirQuestion || self == .programDetail }
  }

  let composer: QuickCommunicationViewModel
  var isParent = false
  /// A parent has said they still want to send this one. Asked again for every reply.
  var parentConfirmed = false

  private(set) var isReady = false
  private(set) var loadFailed = false
  private(set) var said: Said?
  private(set) var reply: CoachTextReply?
  private(set) var couldNotLogCoachText = false
  private(set) var isBusy = false

  var callDay = "" { didSet { syncCallTime() } }
  var callTime = "" { didSet { syncCallTime() } }
  var callZone = "" { didSet { syncCallTime() } }

  private var loggedBy: String?
  private var familyUnitId: String?
  private var loggingCoachText: Task<Bool, Never>?
  /// The exact text handed over, so a later edit is never logged as what the coach got.
  private var handedOffBody: String?
  private var hasLoggedMessage = false

  private let interactionsService: any InteractionsManaging
  private let coachesService: any CoachesManaging
  private let now: () -> Date

  init(
    composer: QuickCommunicationViewModel,
    interactionsService: (any InteractionsManaging)? = nil,
    coachesService: (any CoachesManaging)? = nil,
    now: @escaping () -> Date = { Date() }
  ) {
    self.composer = composer
    self.interactionsService = interactionsService ?? InteractionsServiceImpl(supabaseManager: .shared)
    self.coachesService = coachesService ?? CoachesServiceImpl(supabaseManager: .shared)
    self.now = now
  }

  func configure(
    loggedBy: String?, familyUnitId: String?, athleteUserId: String?, isParent: Bool,
    accessToken: @escaping () async -> String?) {
    self.loggedBy = loggedBy
    self.familyUnitId = familyUnitId
    self.isParent = isParent
    composer.configureContext(
      loggedBy: loggedBy, familyUnitId: familyUnitId, athleteUserId: athleteUserId, accessToken: accessToken)
  }

  func load() async {
    isReady = false
    async let templates: Void = composer.loadTemplates()
    async let inputs: Void = composer.loadResolverInputs()
    _ = await (templates, inputs)
    guard !Task.isCancelled else { return }
    let known = Set(composer.registry.map(\.key))
    // Without its registry entry a blank would reach the coach as a raw placeholder.
    loadFailed = CoachTextReply.allCases.contains { template($0) == nil }
      || !known.isSuperset(of: ["programDetail", "callTime"])
    isReady = true
  }

  private func template(_ reply: CoachTextReply) -> CommunicationTemplate? {
    composer.templates.first { $0.slug == reply.slug && $0.isPredefined == true }
  }

  // MARK: - What the coach said

  /// Going back and picking the same thing keeps what was typed. Something else keeps only the
  /// line about the program, which is true whatever the coach said.
  func pick(_ next: Said) {
    guard next != said else { return }
    let programDetail = composer.authoredValues[Field.programDetail.rawValue]
    said = next
    (callDay, callTime, callZone) = ("", "", "")
    parentConfirmed = false
    handedOffBody = nil
    hasLoggedMessage = false
    let kind: CoachTextReply?
    switch next {
    case .interest: kind = .interest
    case .question: kind = .question
    case .call: kind = nil
    case .invite: kind = .invite
    }
    use(kind, answers: programDetail.map { [Field.programDetail.rawValue: $0] } ?? [:])
  }

  func answerCall(timeWorks: Bool) {
    let next: CoachTextReply = timeWorks ? .callConfirm : .callAlternative
    guard said == .call, next != reply else { return }
    // The time that works and a time to offer instead are never the same one.
    (callDay, callTime, callZone) = ("", "", "")
    use(next, answers: composer.authoredValues)
  }

  private func use(_ next: CoachTextReply?, answers: [String: String]) {
    reply = next
    composer.selectTemplate(next.flatMap(template), channel: .text, answers: answers)
  }

  private func syncCallTime() {
    composer.authoredValues["callTime"] = CoachTextReply.callTime(day: callDay, time: callTime, zone: callZone)
  }

  // MARK: - Blanks

  var fields: [Field] {
    switch reply {
    case .interest: return [.programDetail, .questionBack]
    case .question: return [.answerTheirQuestion, .programDetail]
    case .callConfirm, .callAlternative: return [.programDetail]
    case .invite: return [.eventName, .programDetail, .questionBack]
    case nil: return []
    }
  }

  var asksForCallTime: Bool { reply != nil && reply != .invite }

  func isRequired(_ key: String) -> Bool {
    composer.selectedTemplate?.requiredVariables?.contains(key) == true
  }

  var isCallTimeRequired: Bool { isRequired("callTime") }

  func isLocked(_ field: Field) -> Bool { isParent && field.isAthleteOnly }

  /// Some of the day, time and zone, but not all: the reply would quietly leave the call out.
  var isCallTimeUnfinished: Bool {
    let parts = [callDay, callTime, callZone].map { Optional($0).nonBlankTrimmed }
    return parts.contains { $0 != nil } && parts.contains { $0 == nil }
  }

  enum Blocker: Equatable { case callAnswer, field(Field), callTime }

  /// The first thing to fill before the preview. A locked row never traps a parent here; the
  /// preview still holds the send.
  var blocker: Blocker? {
    guard reply != nil else { return .callAnswer }
    if isCallTimeRequired, composer.authoredValues["callTime"].nonBlankTrimmed == nil { return .callTime }
    let blank = fields.first {
      isRequired($0.rawValue) && !isLocked($0) && composer.authoredValues[$0.rawValue].nonBlankTrimmed == nil
    }
    if let blank { return .field(blank) }
    return isCallTimeUnfinished ? .callTime : nil
  }

  // MARK: - Copy and send

  var canHandOff: Bool {
    let body = composer.messageBody
    return reply != nil && !body.isEmpty && !composer.isSendBlocked
      && !body.contains("{{") && !body.contains("[[")
  }

  /// What the shared pre-send check says has to be fixed first. Other schools are never loaded
  /// here: a coach may ask which ones, so naming them is a fair answer, not a mix-up.
  var blockedReason: String? {
    composer.preSendIssues.first { $0.severity == .block }?.message
  }

  /// Quiet while something is still missing: that has to be fixed first.
  var hints: [ReplyHint] {
    guard let reply, composer.missingRequiredNames.isEmpty else { return [] }
    return ReplyHint.hints(for: reply, text: composer.messageBody, answers: composer.authoredValues)
  }

  var needsParentConfirmation: Bool { isParent && !parentConfirmed }

  /// The composer's warning, without its "Tap Send again": this screen can also copy.
  var warning: String? {
    guard let warning = composer.sendWarning else { return nil }
    return composer.sendArmed
      ? String(localized: "You messaged this program recently. Check your reply, then tap again to go ahead.")
      : warning
  }

  /// True when the reply may leave the app. Sends nothing itself. The athlete can go back and
  /// change the reply while this waits on the network, so only the text it started with counts.
  func clearToHandOff() async -> Bool {
    guard canHandOff, !needsParentConfirmation, !isBusy else { return false }
    isBusy = true
    defer { isBusy = false }
    // The server only treats this as a reply once the coach's text is in the history.
    let checked = composer.messageBody
    await logCoachText()
    let isAllowed = await composer.evaluateGuardrails(.text)
    return isAllowed && composer.messageBody == checked && canHandOff && !needsParentConfirmation
  }

  /// The reply was copied, or opened somewhere that can't say whether it was sent.
  func handedOff() {
    hasLoggedMessage = false
    keepWaiting()
  }

  /// Ask again after a sent reply couldn't be logged.
  func keepWaiting() { handedOffBody = composer.messageBody }

  var isWaitingToHear: Bool { handedOffBody != nil && handedOffBody == composer.messageBody }

  func notSent() { handedOffBody = nil }

  /// The athlete said it went, or Messages confirmed it. False when it couldn't be logged, so
  /// they can try again.
  func logSent() async -> Bool {
    guard !isBusy else { return false }
    isBusy = true
    defer { isBusy = false }
    composer.errorMessage = nil
    if !hasLoggedMessage {
      hasLoggedMessage = true
      await composer.logMessageSend(.text)
    }
    await composer.logSend(.text)
    guard composer.didLogSend else { return false }
    handedOffBody = nil
    return true
  }

  // MARK: - The coach's text

  /// Put the coach's text in the history once, however often the athlete goes back and forth.
  func logCoachText() async {
    let task = loggingCoachText ?? Task { await recordCoachText() }
    loggingCoachText = task
    let isLogged = await task.value
    if !isLogged, loggingCoachText == task { loggingCoachText = nil }
    couldNotLogCoachText = !isLogged
  }

  private func recordCoachText() async -> Bool {
    guard let loggedBy, let familyUnitId else { return false }
    let coach = composer.coach
    do {
      let contacts = try await coachesService.fetchInteractions(coachId: coach.id, limit: 200)
      guard !CoachTextReply.isAlreadyLogged(in: contacts, now: now()) else { return true }
      _ = try await interactionsService.createInteraction(InteractionCreateRequest(
        schoolId: coach.schoolId, coachId: coach.id, type: .text, direction: .inbound, occurredAt: now(),
        subject: String(localized: "Coach texted me"), content: nil, sentiment: nil, loggedBy: loggedBy, familyUnitId: familyUnitId))
      await InMemoryCache.shared.remove(forKey: ListCacheKeys.interactionsForFamily(familyUnitId: familyUnitId))
      await InMemoryCache.shared.remove(forKey: ListCacheKeys.interactionsForAthlete(userId: loggedBy))
      return true
    } catch {
      logger.error("Failed to log the coach's text: \(error.localizedDescription)")
      return false
    }
  }
}
