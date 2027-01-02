import Foundation
import OSLog

private let logger = Logger(
  subsystem: "com.chrisandrikanich.TheRecruitingCompass",
  category: "MessageGoalsViewModel"
)

/// The goals on offer for a coach, and the message each set of choices writes.
/// Mirrors web `useMessageGoals.ts`; `composer` holds the message itself.
@Observable
@MainActor
final class MessageGoalsViewModel {
  nonisolated deinit {}

  typealias Channel = QuickCommunicationViewModel.SendChannel

  /// What the athlete opened: a goal, a blank message, one of the family's templates, or a message from an event.
  enum Start: Equatable {
    case goal(MessageGoal), own, saved, event

    var analyticsName: String {
      switch self {
      case .goal(let goal): return goal.rawValue
      case .own: return "own"
      case .saved: return "saved"
      case .event: return "event"
      }
    }
  }

  enum EventChoice: Hashable {
    case saved(String), schedule, unsaved
  }

  struct Choices: Equatable {
    var referred = false
    /// Write about a need the athlete saw on this school's roster.
    var rosterNeed = false
    /// The closing request, or nil for the one that suits them.
    var ask: AssembledMessage.IntroAsk?
    /// The id of a `standouts` option, or nil for the usual one.
    var standout: String?
    var calls = [CallWindow(), CallWindow()]
    /// How the zone reads in the message, from `CallTimeZone`. Blank until there's one.
    var timeZone = ""
    var items: Set<AssembledMessage.UpdateItem> = []
    var injury = false
    var firstText = false
    var event: EventChoice?
    var registered: Bool?
    var thanks: ThanksFor?
    var reply: ReplyKind?
    var question = AssembledMessage.AreaCoachQuestion.area
    var includeVideo = false
  }

  let composer: QuickCommunicationViewModel
  /// The event this was opened from, which starts its message as soon as it loads.
  let event: EventMessage?
  var isParent = false
  /// The Email or Text button that opened this, if one did.
  @ObservationIgnored var tapped: Channel?
  /// What the athlete asked for on this message: the button, then "Send as".
  private var picked: Channel?

  private(set) var isReady = false
  private(set) var loadFailed = false
  private(set) var start: Start?
  private(set) var choices = Choices()
  private var failure: String?
  private var assembled: [String: AssembledMessage] = [:]
  /// Newest first. Nil when they couldn't be loaded, so nothing is claimed about them.
  private(set) var contacts: [CoachContact]?
  /// Nil when it couldn't be checked.
  private var isSchoolContacted: Bool?
  var isTipDismissed = false

  private let templatesService: any CommunicationTemplatesServicing
  private let coachesService: any CoachesManaging
  let today: () -> String
  private let contactService: SchoolContactService
  let now: () -> Date

  init(
    composer: QuickCommunicationViewModel,
    event: EventMessage? = nil,
    templatesService: (any CommunicationTemplatesServicing)? = nil,
    coachesService: (any CoachesManaging)? = nil,
    today: @escaping () -> String = { LocalDateString.today() },
    contactService: SchoolContactService = SchoolContactService(),
    now: @escaping () -> Date = { Date() }
  ) {
    self.composer = composer
    self.event = event
    self.templatesService = templatesService ?? CommunicationTemplatesServiceImpl()
    self.coachesService = coachesService ?? CoachesServiceImpl(supabaseManager: .shared)
    self.today = today
    self.contactService = contactService
    self.now = now
  }

  // MARK: - Loading

  func load() async {
    isReady = false
    async let templates: Void = composer.loadTemplates()
    async let films: Void = composer.loadVideoLinks()
    async let inputs: Void = composer.loadResolverInputs()
    async let messages = loadAssembled()
    async let past = loadContacts()
    async let schools: Void = composer.loadOtherSchools()
    async let contacted = contactService.isContacted(schoolId: composer.coach.schoolId)
    _ = await (templates, films, inputs, schools)
    assembled = await messages
    contacts = await past
    isSchoolContacted = await contacted
    // Leaving the screen cuts the requests short, so what came back can't be trusted.
    guard !Task.isCancelled else { return }
    loadFailed = assembled["intro"] == nil || assembled["update"] == nil
      || template(TemplateChoice.showcase.email) == nil || composer.registry.isEmpty || !canWriteAboutEvent
    isReady = true
    guard !loadFailed else { return }
    MessageGoalAnalytics.opened(suggested: suggested)
    switch event?.purpose {
    case .invite: open(.event, channel: .email)
    case .thanks(let kind):
      open(.goal(.thanks), channel: .email)
      choices.thanks = kind
    case nil: return
    }
    rewrite()
  }

  private var canWriteAboutEvent: Bool {
    guard let event else { return true }
    guard composer.resolvedContext?.events.contains(where: { $0.id == event.eventId }) == true else { return false }
    // Without past contacts an invite could introduce the athlete to a coach who already knows them.
    if case .invite = event.purpose { return assembled[Self.eventIntroSlug] != nil && contacts != nil }
    return true
  }

  /// A message opened from an event stays about that event.
  var canPickEvent: Bool {
    event == nil && composer.usesEvent && start != .goal(.invite) && start != .goal(.intro)
  }

  /// A follow-up to an event can't be about a call or a visit.
  var thanksKinds: [ThanksFor] {
    if case .thanks = event?.purpose { return [.event, .camp] }
    return ThanksFor.allCases
  }

  /// When this coach may reply. Nil without a sport, since a division-wide date could be the wrong one for them.
  var replyWindow: ContactWindowResult? {
    let sport = composer.resolvedContext?.derived["sport"] ?? ""
    return sport.trimmingCharacters(in: .whitespaces).isEmpty ? nil : composer.contactWindow
  }

  private var attendance: SchoolAttendance {
    if case .invite(let attendance) = event?.purpose { return attendance }
    return .unknown
  }

  private func loadAssembled() async -> [String: AssembledMessage] {
    do {
      return try await templatesService.fetchAssembledMessages()
    } catch {
      logger.error("Load assembled messages failed: \(error.localizedDescription)")
      return [:]
    }
  }

  private func loadContacts() async -> [CoachContact]? {
    do {
      return try await coachesService.fetchInteractions(coachId: composer.coach.id, limit: 200)
        .sorted { $0.displayDate > $1.displayDate }
        .map { CoachContact(type: $0.type, direction: $0.direction, date: LocalDateString.today(now: $0.displayDate)) }
    } catch {
      logger.error("Load contacts for goals failed: \(error.localizedDescription)")
      return nil
    }
  }

  private func template(_ slug: String) -> CommunicationTemplate? {
    composer.templates.first { $0.slug == slug }
  }

  // MARK: - Which goals, in which order

  var hasEmail: Bool { composer.mailtoURL() != nil }
  var hasPhone: Bool { composer.smsURL() != nil }

  var canDirectMessage: Bool { composer.instagramURL != nil && assembled[Self.directIntroSlug] != nil }
  private static let directIntroSlug = "intro-dm"
  private static let eventIntroSlug = "event-intro"

  private static let areaCoachSlug = "area-coach"

  /// Nil without the school, which says whether a coach is already saved, or the email to offer.
  private var areaCoach: AreaCoachState? {
    guard assembled[Self.areaCoachSlug] != nil, let school = composer.school else { return nil }
    return AreaCoachState.of(
      areaCoachId: school.areaCoachId, source: school.areaCoachSource, coachId: composer.coach.id,
      isSchoolContacted: isSchoolContacted)
  }

  /// Without an email address: the intro has a direct message, the others a text.
  private var available: [MessageGoal] {
    if hasEmail { return MessageGoal.allCases.filter { $0 != .areaCoach || assembled[Self.areaCoachSlug] != nil } }
    return (canDirectMessage ? [.intro] : []) + (hasPhone ? [.update, .thanks] : [])
  }

  var suggested: MessageGoal? {
    guard let contacts else { return nil }
    let events = (composer.resolvedContext?.events ?? []).compactMap { event -> MessageGoal.UpcomingEvent? in
      guard let type = event.type, let start = event.startDate else { return nil }
      return .init(type: type, startDate: String(start.prefix(10)))
    }
    let goal = MessageGoal.suggested(today: today(), contacts: contacts, events: events, areaCoach: areaCoach)
    return available.contains(goal) ? goal : nil
  }

  var goals: [MessageGoal] {
    guard let suggested else { return available }
    return [suggested] + available.filter { $0 != suggested }
  }

  /// None without the registry: a blank detail would reach the coach as a raw placeholder.
  var savedTemplates: [CommunicationTemplate] {
    guard !composer.registry.isEmpty else { return [] }
    return composer.templates.filter { template in
      template.isPredefined != true && (template.type == .message ? hasPhone : template.type == .email && hasEmail)
    }
  }

  // MARK: - The message being written

  var invitable: [EventLite] {
    composer.upcomingEvents.filter { event in
      event.id != nil && event.startDate != nil && event.type.map(MessageGoal.playing.contains) == true
    }
  }

  private var invited: EventLite? {
    guard case .saved(let id) = choices.event else { return nil }
    return invitable.first { $0.id == id }
  }

  private func templates(for event: EventLite, registered: Bool) -> TemplateChoice? {
    guard let type = event.type, let startDate = event.startDate else { return nil }
    return InvitedEvent.templates(
      for: InvitedEvent(
        type: type, schoolId: event.schoolId, registered: registered, startDate: startDate, endDate: event.endDate),
      schoolId: composer.coach.schoolId, today: today())
  }

  /// The school's own camp, saved without a registration.
  var asksRegistration: Bool {
    guard start == .goal(.invite), let invited else { return false }
    return templates(for: invited, registered: invited.registered) == nil
  }

  // MARK: - The intro's options

  static let usualStandout = "usual"
  static let noStandout = "none"

  var hasRosterNeed: Bool { assembled[Self.rosterNeedSlug] != nil }
  private static let rosterNeedSlug = "roster-need"

  /// A game, showcase or tournament. A camp is the coach's to run, not to visit.
  var introEvents: [EventLite] { invitable.filter { $0.type != .camp } }

  var closing: AssembledMessage.IntroAsk { introSituation.closing }
  var mayNotReplyYet: Bool { composer.contactStatus != .open }

  private var introSituation: AssembledMessage.IntroSituation {
    AssembledMessage.IntroSituation(
      grade: composer.resolvedContext?.tables["users"]?["graduation_year"].flatMap(Int.init)
        .map { GradeLevelHelper.calculateCurrentGrade(graduationYear: $0) },
      contact: composer.contactStatus, referred: choices.referred, ask: choices.ask, hasEvent: !introEvents.isEmpty,
      callTimes: CallWindow.text(for: choices.calls, timeZone: choices.timeZone))
  }

  /// What the subject can lead with, and which one it's using.
  var standouts: (options: [SubjectStandout], selected: String) {
    let values = composer.resolvedValues()
    let options = SubjectStandout.options(metrics: composer.resolvedContext?.metrics ?? [], resolved: values)
    let usual = AssembledMessage.usualStandout(introSituation, resolved: values)
    let same = options.first { $0.text == usual }
    let extra = same != nil || (usual.isEmpty && !choices.referred)
      ? nil
      : SubjectStandout(
        id: Self.usualStandout, text: usual.isEmpty ? String(localized: "Who referred me") : usual)
    return (
      [extra].compactMap { $0 } + options + [.init(id: Self.noStandout, text: String(localized: "Nothing"))],
      choices.standout ?? extra?.id ?? same?.id ?? Self.noStandout)
  }

  private var standoutText: String? {
    switch choices.standout {
    case nil, Self.usualStandout: return nil
    case Self.noStandout: return ""
    case let id: return standouts.options.first { $0.id == id }?.text
    }
  }

  /// Library templates for the choices so far; nil until there's one to use.
  private var choice: TemplateChoice? {
    switch start {
    case .goal(.update):
      // The email is the assembled update unless it's about an injury.
      return choices.injury
        ? .injury : TemplateChoice(email: "update", text: TemplateChoice.updateText(isFirstText: choices.firstText))
    case .goal(.invite):
      switch choices.event {
      case .schedule: return InvitedEvent.templates(for: nil, schoolId: nil, today: today())
      case .unsaved: return .showcase
      case .saved, nil:
        guard let invited else { return nil }
        return templates(for: invited, registered: invited.registered || choices.registered == true)
      }
    case .goal(.thanks): return choices.thanks?.templates
    case .goal(.reply): return choices.reply?.templates
    case .goal(.intro), .goal(.areaCoach), .own, .saved, .event, nil: return nil
    }
  }

  var channels: [Channel] {
    let texts = start == .own || choice?.text != nil
    return (hasEmail ? [.email] : []) + (hasPhone && texts ? [.text] : [])
      + (canDirectMessage && start == .goal(.intro) ? [.dm] : [])
  }

  /// Said when the athlete asked for a text and this message has none.
  var noTextNotice: String? {
    guard picked == .text, hasPhone, start != .saved, unmadeChoice == nil, !channels.contains(.text) else { return nil }
    return composer.channel == .dm
      ? String(localized: "This message can't be sent as a text, so it's written for Instagram.")
      : String(localized: "This message can't be sent as a text, so it's written as an email.")
  }

  /// What still holds this message, in plain words.
  var blocked: String? { failure ?? unmadeChoice }

  private var unmadeChoice: String? {
    switch start {
    case .goal(.update):
      return composer.channel == .email && !choices.injury && choices.items.isEmpty
        ? String(localized: "Choose at least one thing that's new.") : nil
    case .goal(.invite):
      guard choices.event != nil else { return String(localized: "Choose an event.") }
      guard asksRegistration, choices.registered != true else { return nil }
      return choices.registered == nil
        ? String(localized: "Say whether you've registered for this camp.")
        : String(localized: "Register for the camp first. This message tells the coach you're coming.")
    case .goal(.thanks):
      guard choices.thanks != nil else { return String(localized: "Choose what just happened.") }
      return channels.isEmpty
        ? String(localized: "Add an email for \(composer.coach.firstName) to send this one.") : nil
    case .goal(.reply):
      return choices.reply == nil ? String(localized: "Choose what you want to do.") : nil
    case .goal(.intro), .goal(.areaCoach), .own, .saved, .event, nil:
      return nil
    }
  }

  // MARK: - Actions

  func begin(_ next: MessageGoal) {
    open(.goal(next), channel: hasEmail ? .email : next == .intro ? .dm : .text)
    if next == .intro {
      choices.event = introEvents.first?.id.map(EventChoice.saved)
      choices.timeZone = CallTimeZone(identifier: TimeZone.current.identifier)?.rawValue ?? ""
    }
    if next == .thanks, suggested == .thanks { choices.thanks = thanksForLastContact }
    rewrite()
  }

  func beginOwn() {
    let asksForText = tapped == .text && hasPhone
    open(.own, channel: asksForText || !hasEmail ? .text : .email)
  }

  func beginSaved(_ template: CommunicationTemplate) {
    open(.saved, channel: template.type == .message ? .text : .email)
    composer.selectTemplate(template, looksAhead: false)
    composer.seedStarters(isParent: isParent)
  }

  private func open(_ next: Start, channel: Channel) {
    choices = Choices()
    failure = nil
    isTipDismissed = false
    start = next
    picked = tapped
    composer.selectTemplate(nil, channel: channel)
    MessageGoalAnalytics.picked(
      next.analyticsName, suggested: suggested.map { next == .goal($0) } ?? false)
  }

  /// An in-person visit is left out: it's also how a meeting at an event is logged, and the
  /// visit template thanks the coach for time on campus.
  private var thanksForLastContact: ThanksFor? {
    let met = CoachContact.past(contacts ?? [], today: today()).first(where: \.isCallOrVisit)
    switch met?.type {
    case .phoneCall, .virtualMeeting: return .call
    case .officialVisit, .unofficialVisit: return .visit
    default: return nil
    }
  }

  /// Apply a choice, keeping what the athlete has typed unless it was about something else.
  func choose(_ change: (inout Choices) -> Void) {
    let before = choices
    change(&choices)
    if choices.ask == .event, choices.event == nil { choices.event = .unsaved }
    guard choices != before else { return }
    var answers: [String: String]? = composer.authoredValues
    if choices.event != before.event {
      choices.registered = nil
      for key in TemplateComputed.perEventKeys { answers?[key] = nil }
    }
    if choices.thanks != before.thanks || choices.reply != before.reply || choices.injury != before.injury {
      answers = nil
    }
    if choices.includeVideo && !before.includeVideo && answers?["filmLink"].nonBlankTrimmed == nil,
      let film = composer.defaultFilmLink {
      answers?["filmLink"] = film
    }
    rewrite(answers: answers)
  }

  func setChannel(_ next: Channel) {
    guard next != composer.channel else { return }
    picked = next
    // A blank message is kept as is. A text shows no subject, but it's there for going back to email.
    guard start != .own else { return composer.channel = next }
    let eventId = composer.selectedEventId
    composer.channel = next
    rewrite(answers: composer.authoredValues, eventId: eventId)
  }

  /// Rewrite the message for the choices as they are now.
  private func rewrite(answers: [String: String]? = nil, eventId: String? = nil) {
    var channel = composer.channel
    if let picked, channels.contains(picked) {
      channel = picked
    } else if !channels.contains(channel), let first = channels.first {
      channel = first
    }
    composer.channel = channel
    failure = nil
    guard unmadeChoice == nil else {
      composer.selectTemplate(nil, channel: channel, answers: answers)
      return
    }
    let introSlug = choices.rosterNeed ? Self.rosterNeedSlug : "intro"
    let slug = channel == .dm ? Self.directIntroSlug
      : start == .event ? Self.eventIntroSlug
      : start == .goal(.intro) ? introSlug
      : start == .goal(.areaCoach) ? Self.areaCoachSlug : (channel == .text ? choice?.text : choice?.email)
    guard let slug, let template = assembledTemplate(slug) ?? template(slug) else {
      composer.selectTemplate(nil, channel: channel, answers: answers)
      failure = String(localized: "Couldn't load this message. Close it and try again.")
      return
    }
    composer.selectTemplate(
      template, channel: channel, wording: wording(for: slug),
      labels: labels(for: slug),
      looksAhead: start != .goal(.thanks) && start != .goal(.update),
      closingStarters: closingStarters(for: slug),
      answers: answers, eventId: eventId ?? event?.eventId ?? (isAboutEvent ? invited?.id : nil),
      asksAreaCoach: slug == Self.areaCoachSlug, skipsTimingWarning: skipsTimingWarning(for: slug))
    composer.seedStarters(isParent: isParent)
  }

  /// The first intro to the saved area coach follows the question that found them.
  private func skipsTimingWarning(for slug: String) -> Bool {
    (slug == "intro" || slug == Self.rosterNeedSlug) && !composer.coach.id.isEmpty
      && composer.school?.areaCoachId == composer.coach.id && contacts?.isEmpty == true
  }

  private func labels(for slug: String) -> [String: String] {
    switch slug {
    case "update": ["updateHook": String(localized: "Your new results")]
    case Self.eventIntroSlug: ["updateHook": String(localized: "What's new, like your schedule or new results")]
    default: [:]
    }
  }

  /// The intro keeps its event while another closing is picked, but only an invitation is about it.
  private var isAboutEvent: Bool {
    start != .goal(.intro) || (closing == .event && composer.channel != .dm)
  }

  /// Questions to end a first text or direct message with; none for anything else.
  private func closingStarters(for slug: String) -> [String] {
    let channel: FirstContact.Channel
    switch slug {
    case Self.directIntroSlug: channel = .dm
    case TemplateChoice.updateText(isFirstText: true): channel = .text
    default: return []
    }
    return FirstContact.closingStarters(
      channel: channel, canCall: composer.contactStatus == .open, schoolName: composer.schoolName ?? "")
  }

  private func assembledTemplate(_ slug: String) -> CommunicationTemplate? {
    guard let message = assembled[slug] else { return nil }
    return CommunicationTemplate(
      id: slug, userId: "",
      name: name(for: slug),
      type: .email, body: message.body, variables: nil, createdAt: "", updatedAt: "",
      subject: message.subject, slug: slug, requiredVariables: message.requiredVariables, isPredefined: true)
  }

  private func name(for slug: String) -> String {
    switch slug {
    case "update": String(localized: "Update")
    case Self.eventIntroSlug: String(localized: "Event message")
    case Self.areaCoachSlug: String(localized: "Find my area coach")
    default: String(localized: "Introduction")
    }
  }

  private func wording(for slug: String) -> (([String: String]) -> AssembledMessage.Wording)? {
    let beforeContactDate = composer.contactWindowState == .pre
    switch slug {
    case "intro", Self.rosterNeedSlug:
      var situation = introSituation
      situation.standout = standoutText
      return { AssembledMessage.introWording(situation, resolved: $0) }
    case "update":
      let situation = AssembledMessage.UpdateSituation(
        items: choices.items,
        opening: AssembledMessage.updateOpening(contacts: contacts ?? [], today: today()),
        beforeContactDate: beforeContactDate)
      return { AssembledMessage.updateWording(situation, resolved: $0) }
    case Self.areaCoachSlug:
      let (question, includeVideo) = (choices.question, choices.includeVideo)
      return { AssembledMessage.areaCoachWording(question: question, includeVideo: includeVideo, resolved: $0) }
    case Self.eventIntroSlug:
      let situation = EventIntroSituation(
        attendance: attendance, contact: composer.contactStatus,
        followUp: CoachContact.hasReachedOut(contacts ?? [], today: today()))
      return { AssembledMessage.eventIntroWording(situation, resolved: $0) }
    default:
      return nil
    }
  }

  /// Which kind of detail led the subject, never the detail.
  private var standoutKind: String {
    standouts.selected.split(separator: ":").first.map(String.init) ?? Self.noStandout
  }

  /// The message was handed to Mail or Messages.
  func handedOff() {
    guard let start else { return }
    var addOns: [String] = []
    let isEmailIntro = start == .goal(.intro) && composer.channel == .email
    if isEmailIntro, choices.referred { addOns = ["referred"] }
    if start == .goal(.areaCoach) {
      addOns = [choices.question.rawValue] + (choices.includeVideo ? ["film"] : [])
    }
    if start == .goal(.update), !choices.injury, composer.channel == .email {
      addOns = AssembledMessage.UpdateItem.allCases.filter(choices.items.contains).map(\.rawValue)
    }
    let variant: String?
    switch start {
    case .goal, .event: variant = composer.selectedTemplate?.slug
    case .own, .saved: variant = start.analyticsName
    }
    MessageGoalAnalytics.handedOff(
      goal: start.analyticsName, channel: composer.channel.rawValue,
      variant: variant, addOns: addOns,
      intro: isEmailIntro ? (closing: closing.rawValue, standout: standoutKind) : nil)
  }
}
