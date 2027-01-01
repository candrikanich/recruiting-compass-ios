import Foundation
import Observation

@Observable
@MainActor
final class PublicProfileViewModel {
    nonisolated deinit {}

    private let service: PublicProfileManaging
    private let authManager: AuthManaging
    private let targetUserId: String?
    private let familyUnitId: String?
    private let preferenceService: PreferenceManaging
    private let schoolsService: SchoolsManaging
    private let videoLinksService: VideoLinksManaging
    private let photoService: ProfilePhotoManaging
    private let metricsService: ResumeManaging
    private let guardianService: GuardianManaging

    var profile: PlayerProfile?
    /// Kinds of metric the preview leaves off because no reading of theirs says where it came from.
    private(set) var leftOffMetrics: [String] = []
    /// True while a self-signed-up 13-17 player's guardian hasn't confirmed
    /// yet. Publishing (not editing) is locked while this is true — COPPA-
    /// adjacent, mirrors web's `assertGuardianConfirmed` on `is_published`.
    var isGuardianPending = false
    var bio: String = ""
    var vanitySlug: String = ""
    var isPublished: Bool = false
    var headerColor: HeaderColor = .slate
    var lookingFor: String = ""
    var valuesTags: [String] = []
    var awards: [ProfileAward] = []
    var commitmentStatus: CommitmentStatus = .uncommitted
    var committedSchoolId: String?
    /// Ordered section rows for the Section Configuration editor. Order in
    /// this array IS the display/save order (parity with web `section_config`).
    var sections: [ProfileSection] = DefaultSectionOrder.keys.map { ProfileSection(key: $0, visible: true) }
    /// Web's "Athletic details and social links" toggle: gates social handles, jersey number and
    /// athletic details on the public page. Defaults to the adult column default until a profile loads.
    var showAthletic: Bool = true
    /// Set once a dismiss succeeds, so the note stays gone until the next load returns the server's own stamp.
    private var athleticNoticeDismissed = false
    private(set) var isDismissingAthleticNotice = false
    /// Why the last dismiss failed; the note stays visible alongside it.
    private(set) var athleticNoticeError: String?
    var availableSchools: [School] = []
    var isLoading = false
    var slugError: String?
    var saveError: String?
    /// True while the family's plan is read-only. Only unpublishing is allowed then (web#2214): `save()` and
    /// publishing send nothing, so no other field can be written.
    var isReadOnly = false
    /// Why the last unpublish failed; shown beside the Published toggle.
    var publishError: String?
    /// True while a Published change is in flight; the toggle is disabled so a second tap cannot race the first.
    private(set) var isUpdatingPublish = false
    private(set) var cardData: PublicProfileData?
    /// Why the first load failed; nil until a load has failed and again once one succeeds.
    private(set) var loadError: String?
    /// The server's own words for a failed load (e.g. a 403); preferred over generic copy when a save is refused.
    private var loadServerMessage: String?

    enum LoadState: Equatable {
        case loading
        case loaded
        case failed(String)
    }

    /// The editor renders only for `.loaded`: its fields are client defaults until the stored profile arrives,
    /// so showing them would let the user edit (and see "live & public" for) values that were never saved.
    var loadState: LoadState {
        if profile != nil { return .loaded }
        return loadError.map(LoadState.failed) ?? .loading
    }

    enum ContentState: Equatable {
        case selectAthlete
        case unconfigured
        case loading
        case failed(String)
        case editor
    }

    /// What `PublicTab` renders. The view switches over this exhaustively, so a branch cannot be dropped silently.
    var contentState: ContentState {
        Self.contentState(hasNoEditableProfile: hasNoEditableProfile, isConfigured: isConfigured, loadState: loadState)
    }

    static func contentState(hasNoEditableProfile: Bool, isConfigured: Bool, loadState: LoadState) -> ContentState {
        if hasNoEditableProfile { return .selectAthlete }
        if !isConfigured { return .unconfigured }
        switch loadState {
        case .loading: return .loading
        case .failed(let message): return .failed(message)
        case .loaded: return .editor
        }
    }

    static let unpublishFailedMessage = String(localized: "Couldn't unpublish your profile. Try again.")
    static let lapsedNotice = String(
        localized: "Your plan is read-only, so your profile is hidden. You can still unpublish it."
    )

    private static let notLoadedMessage = String(
        localized: "Your profile didn't load, so changes can't be saved. Reopen this screen to retry."
    )
    private static let loadFailedMessage = String(
        localized: "Couldn't load your public profile. Please try again."
    )

    /// Fixed at init so a view test can host the editor without a configured backend.
    let isConfigured: Bool

    init(
        service: PublicProfileManaging,
        authManager: AuthManaging,
        targetUserId: String? = nil,
        familyUnitId: String? = nil,
        preferenceService: PreferenceManaging = PreferenceServiceImpl(supabaseManager: .shared),
        schoolsService: SchoolsManaging = SchoolsServiceImpl(supabaseManager: .shared),
        videoLinksService: VideoLinksManaging = VideoLinksServiceImpl(),
        photoService: ProfilePhotoManaging = ProfilePhotoServiceImpl(),
        metricsService: ResumeManaging = ResumeServiceImpl(),
        guardianService: GuardianManaging = GuardianServiceImpl(),
        isConfigured: Bool = SupabaseConfig.apiBaseURL != nil
    ) {
        self.isConfigured = isConfigured
        self.service = service
        self.authManager = authManager
        self.targetUserId = targetUserId
        self.familyUnitId = familyUnitId
        self.preferenceService = preferenceService
        self.schoolsService = schoolsService
        self.videoLinksService = videoLinksService
        self.photoService = photoService
        self.metricsService = metricsService
        self.guardianService = guardianService
    }

    private var token: String? { get async { await authManager.currentAccessToken() } }

    /// `token` is read when a request is sent, so a retry is safe only for the account that sent the first try.
    private func isSignedIn(as account: String?) -> Bool { authManager.user?.id == account }

    /// A parent has no public profile of their own (family spec §9 item 17). True when a parent is
    /// viewing this editor without a selected athlete, so load/save must not run at all.
    var hasNoEditableProfile: Bool {
        authManager.user?.role == .parent && (targetUserId == nil || targetUserId == authManager.user?.id)
    }

    /// The athlete this editor is pinned to (fixed at init). nil = the caller's own row (player accounts).
    private var athleteId: String? {
        guard let targetUserId, targetUserId != authManager.user?.id else { return nil }
        return targetUserId
    }

    /// Fails open on any lookup error — a status-check failure must never
    /// fabricate a publish lock.
    func refreshGuardianStatus() async {
        guard let token = await token else { return }
        if let status = try? await guardianService.fetchStatus(accessToken: token) {
            isGuardianPending = status.locked
        }
    }

    /// `includeSchools` is only needed by the editor's committed-school picker; the dashboard card never shows it.
    func load(includeSchools: Bool = true) async {
        isLoading = true
        defer { isLoading = false }
        if profile == nil { loadError = nil; loadServerMessage = nil }
        if includeSchools { availableSchools = await fetchSchoolsData() }
        guard !hasNoEditableProfile else { return }
        let athleteId = athleteId
        let account = authManager.user?.id
        do {
            guard let loaded = try await service.fetchProfile(athleteId: athleteId, accessToken: token) else {
                return markLoadFailed(message: nil)
            }
            apply(loaded)
        } catch PublicProfileAPIError.unauthorized {
            let refreshed = await retryAfterRefresh(startedBy: account) {
                try await self.service.fetchProfile(athleteId: athleteId, accessToken: self.token)
            }
            if let refreshed, let profile = refreshed {
                apply(profile)
            } else {
                markLoadFailed(message: nil)
            }
        } catch PublicProfileAPIError.serverMessage(let message) {
            markLoadFailed(message: message)
        } catch {
            markLoadFailed(message: nil)
        }
    }

    /// `loadState` stays `.loaded` when a reload fails after a successful load: those values are ones the user saw.
    private func markLoadFailed(message: String?) {
        loadServerMessage = message
        loadError = message ?? Self.loadFailedMessage
    }

    /// Applies the Published toggle. Unpublishing sends only `is_published: false` — the one write a read-only
    /// family keeps — and the toggle shows the server's answer: a failure puts it back on Published.
    func setPublished(_ requested: Bool) async {
        guard let persisted = profile?.isPublished, requested != persisted else { return }
        let account = authManager.user?.id
        publishError = nil
        isUpdatingPublish = true
        defer { isUpdatingPublish = false }
        if requested {
            guard !isReadOnly else { return isPublished = persisted }
            await save()
            if isSignedIn(as: account), saveError == nil, slugError == nil { profile?.isPublished = true }
            return
        }
        let payload = UpdateProfilePayload(isPublished: false, athleteId: athleteId)
        do {
            do {
                try await service.updateProfile(payload, accessToken: token)
            } catch PublicProfileAPIError.unauthorized {
                _ = try await authManager.refreshSession()
                guard isSignedIn(as: account) else { return isPublished = persisted }
                try await service.updateProfile(payload, accessToken: token)
            }
            profile?.isPublished = false
        } catch {
            isPublished = persisted
            if isSignedIn(as: account) { publishError = Self.unpublishFailedMessage }
        }
    }

    func save() async {
        saveError = nil
        guard !isReadOnly else { return }
        guard !hasNoEditableProfile else {
            saveError = String(localized: "Select an athlete to edit their public profile.")
            return
        }
        // The editor's fields are client defaults until a load succeeds; sending them would
        // overwrite the stored profile with values the user never saw.
        guard profile != nil else {
            saveError = loadServerMessage ?? Self.notLoadedMessage
            return
        }
        // Slug validity is independent of the other fields: an invalid/reserved local slug
        // must not block persisting the rest. Only the vanity_slug key itself is conditional;
        // when invalid it's omitted so the server keeps the existing slug.
        var slugToSend: String??
        switch SlugValidator.validate(vanitySlug) {
        case .empty, .valid:
            slugError = nil
            slugToSend = .some(vanitySlug.isEmpty ? nil : vanitySlug)
        case .invalidFormat:
            slugError = String(localized: "Use lowercase letters, numbers, and hyphens only.")
            slugToSend = nil
        case .reserved:
            slugError = String(localized: "That custom URL is reserved.")
            slugToSend = nil
        }
        let payload = buildPayload(slugToSend: slugToSend)
        let account = authManager.user?.id
        do {
            try await service.updateProfile(payload, accessToken: token)
        } catch PublicProfileAPIError.slugTaken {
            slugError = String(localized: "That custom URL is already taken.")
        } catch PublicProfileAPIError.slugInvalid {
            slugError = String(localized: "That custom URL is invalid or reserved.")
        } catch PublicProfileAPIError.unauthorized {
            await retrySaveAfterRefresh(payload, startedBy: account)
        } catch {
            saveError = (error as? LocalizedError)?.errorDescription
                ?? String(localized: "Couldn't save changes. Please try again.")
        }
    }

    /// An `.unknown` status is never written back, so the dependent school id must be left untouched
    /// (outer nil = omit) rather than cleared with an explicit null.
    private var committedSchoolPayload: String?? {
        switch commitmentStatus {
        case .unknown: return nil
        case .committed: return .some(committedSchoolId)
        default: return .some(nil)
        }
    }

    private func buildPayload(slugToSend: String??) -> UpdateProfilePayload {
        UpdateProfilePayload(
            bio: .some(bio.isEmpty ? nil : bio),
            isPublished: isPublished,
            headerColor: headerColor.rawValue,
            vanitySlug: slugToSend,
            lookingFor: .some(lookingFor.isEmpty ? nil : lookingFor),
            valuesTags: valuesTags,
            awards: awards,
            commitmentStatus: commitmentStatus,
            committedSchoolId: committedSchoolPayload,
            sectionConfig: sections,
            showAthletic: showAthletic,
            athleteId: athleteId
        )
    }

    /// Retries a failed save once after a token refresh. Unlike a bare `try?`, a slug
    /// conflict or server error on the retry is surfaced to the user rather than dropped.
    private func retrySaveAfterRefresh(_ payload: UpdateProfilePayload, startedBy account: String?) async {
        _ = try? await authManager.refreshSession()
        guard isSignedIn(as: account) else { return }
        do {
            try await service.updateProfile(payload, accessToken: token)
        } catch where !isSignedIn(as: account) {
            return
        } catch PublicProfileAPIError.slugTaken {
            slugError = String(localized: "That custom URL is already taken.")
        } catch PublicProfileAPIError.slugInvalid {
            slugError = String(localized: "That custom URL is invalid or reserved.")
        } catch {
            saveError = (error as? LocalizedError)?.errorDescription
                ?? String(localized: "Couldn't save changes. Please try again.")
        }
    }

    func validateSlug() {
        switch SlugValidator.validate(vanitySlug) {
        case .empty, .valid: slugError = nil
        case .invalidFormat:
            slugError = String(localized: "Use lowercase letters, numbers, and hyphens only.")
        case .reserved:
            slugError = String(localized: "That custom URL is reserved.")
        }
    }

    // MARK: - Athletic-details hidden note (web#2172)

    /// Same conditions as web `showAthleticNotice`: the backfill hid the details, the family hasn't dismissed
    /// the note, and the details are still hidden (turning them back on makes the note moot).
    var showAthleticNotice: Bool {
        guard let profile, !athleticNoticeDismissed else { return false }
        return profile.athleticHiddenNoticeAt != nil
            && profile.athleticHiddenNoticeDismissedAt == nil
            && !showAthletic
    }

    /// Persists the dismissal server-side (so it holds across devices). The note only goes away once the
    /// server accepted it; a failure keeps it visible with an error.
    func dismissAthleticNotice() async {
        // A lapsed family's write is refused server-side; the view disables the control, this keeps direct calls quiet.
        guard !isDismissingAthleticNotice, !isReadOnly else { return }
        isDismissingAthleticNotice = true
        athleticNoticeError = nil
        defer { isDismissingAthleticNotice = false }
        let payload = UpdateProfilePayload(dismissAthleticNotice: true, athleteId: athleteId)
        let account = authManager.user?.id
        do {
            try await service.updateProfile(payload, accessToken: token)
            athleticNoticeDismissed = true
        } catch PublicProfileAPIError.unauthorized {
            let refreshed: Void? = await retryAfterRefresh(startedBy: account) {
                try await self.service.updateProfile(payload, accessToken: self.token)
            }
            if refreshed != nil {
                athleticNoticeDismissed = true
            } else if isSignedIn(as: account) {
                athleticNoticeError = Self.dismissFailedMessage
            }
        } catch {
            athleticNoticeError = Self.dismissFailedMessage
        }
    }

    private static let dismissFailedMessage = String(localized: "Couldn't dismiss this. Try again.")

    // MARK: - Debounced text saves

    enum DebouncedField: Hashable { case bio, lookingFor }

    private var debouncedSaves: [DebouncedField: Task<Void, Never>] = [:]
    var hasPendingDebouncedSave: Bool { !debouncedSaves.isEmpty }

    /// Debounced auto-save, since `TextEditor` has no reliable commit event. The task is tied to this
    /// view model, so it can only write to the athlete this editor is pinned to, and it clears itself
    /// once fired so a later flush doesn't re-send the whole profile.
    func scheduleDebouncedSave(_ field: DebouncedField, delay: Duration = .milliseconds(700)) {
        debouncedSaves[field]?.cancel()
        debouncedSaves[field] = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            debouncedSaves[field] = nil
            await save()
            await assembleCard()
        }
    }

    /// Saves now if an edit is still waiting on its debounce (athlete switch, navigation away).
    func flushPendingSaves() async {
        guard hasPendingDebouncedSave else { return }
        debouncedSaves.values.forEach { $0.cancel() }
        debouncedSaves = [:]
        await save()
    }

    // MARK: - Section Configuration (reorder + eye toggle)

    func isSectionVisible(_ key: ProfileSectionKey) -> Bool {
        sections.first { $0.key == key }?.visible ?? false
    }

    func toggleSectionVisibility(_ key: ProfileSectionKey) {
        guard let index = sections.firstIndex(where: { $0.key == key }) else { return }
        sections[index].visible.toggle()
    }

    /// Manual reimplementation of `Array.move(fromOffsets:toOffset:)` (a SwiftUI
    /// extension) so this file stays SwiftUI-free — the ViewModel layer imports
    /// only `Foundation`/`Observation`.
    func moveSections(fromOffsets source: IndexSet, toOffset destination: Int) {
        let moving = source.map { sections[$0] }
        for index in source.sorted(by: >) { sections.remove(at: index) }
        let adjustedDestination = destination - source.filter { $0 < destination }.count
        sections.insert(contentsOf: moving, at: min(max(adjustedDestination, 0), sections.count))
    }

    // MARK: - Values tags (max 12, ≤60 chars)

    func addValueTag(_ raw: String) {
        let trimmed = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        guard !trimmed.isEmpty, valuesTags.count < 12, !valuesTags.contains(trimmed) else { return }
        valuesTags.append(trimmed)
    }

    func removeValueTag(_ tag: String) {
        valuesTags.removeAll { $0 == tag }
    }

    // MARK: - Awards

    func addAward(title: String, year: Int?) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        awards.append(ProfileAward(title: String(trimmed.prefix(120)), year: year))
    }

    func removeAward(_ award: ProfileAward) {
        awards.removeAll { $0.id == award.id }
    }

    /// Built from persisted server truth (`profile`), not the live-editable `vanitySlug` field,
    /// so Copy never hands out a not-yet-accepted slug.
    var shareURL: URL? {
        guard let profile, let base = SupabaseConfig.apiBaseURL else { return nil }
        let persistedSlug = profile.vanitySlug
        let slug = persistedSlug.flatMap { $0.isEmpty ? nil : $0 } ?? profile.hashSlug
        return base.appendingPathComponent("p").appendingPathComponent(slug)
    }

    /// Assembles native card-preview data from existing iOS services, scoped to
    /// `targetUserId` (or the current user) and gated on the VM's live section
    /// visibility state so the preview updates immediately when a toggle/reorder
    /// flips, without waiting for `save()`.
    func assembleCard() async {
        guard let uid = targetUserId ?? authManager.user?.id else {
            cardData = nil
            leftOffMetrics = []
            return
        }

        let isSelf = uid == authManager.user?.id
        let selfName = authManager.user?.fullName

        // Fetched sequentially rather than via concurrent `async let`: the shared,
        // non-Sendable service/mock instances aborted under the CI simulator's
        // stricter concurrency runtime (SIGABRT). Card assembly is a one-off user
        // action, so the small added latency is an acceptable trade for stability.
        let details: PlayerDetails? = try? await preferenceService.fetchPreferences(
            category: .player, userId: uid
        )
        let photoUrl = try? await photoService.currentPhotoURL(userId: uid)
        let videos = (try? await videoLinksService.fetchVideoLinks(userId: uid)) ?? []
        // A failed read leaves the metrics off and the rest of the preview showing.
        let metricRows = (try? await metricsService.fetchMetrics(athleteId: uid)) ?? []
        // A parent viewing an athlete's card has no self name to use; look it up (RLS-gated).
        let name = (isSelf ? selfName : (try? await photoService.fullName(userId: uid))) ?? ""

        leftOffMetrics = isSectionVisible(.metrics) ? SourcedReadings(metricRows).unsourced : []
        cardData = PublicProfileData(
            playerName: name,
            photoUrl: photoUrl,
            headerColor: headerColor,
            bio: bio.isEmpty ? nil : bio,
            academics: isSectionVisible(.academics) ? academicsSection(from: details) : nil,
            credentials: showAthletic ? credentialsRow(from: details) : nil,
            metrics: isSectionVisible(.metrics) ? Self.buildMetrics(from: metricRows) : nil,
            film: isSectionVisible(.film) ? Self.buildFilm(from: videos) : nil,
            lookingFor: isSectionVisible(.values) ? (lookingFor.isEmpty ? nil : lookingFor) : nil,
            valuesTags: isSectionVisible(.values) ? valuesTags : [],
            teamHistory: isSectionVisible(.teamHistory) ? Self.buildTeamHistory(from: details) : nil,
            awards: isSectionVisible(.awards) ? awards.map { PublicProfileData.AwardEntry(title: $0.title, year: $0.year) } : nil,
            social: showAthletic ? socialSection(from: details) : nil,
            commitmentStatus: commitmentStatus,
            committedSchoolName: committedSchoolId.flatMap { id in availableSchools.first { $0.id == id }?.name },
            updatedAt: profile.flatMap { PublicProfileViewModel.parseDate($0.updatedAt) },
            visibleSectionOrder: sections.filter(\.visible).map(\.key)
        )
    }

    private static func parseDate(_ raw: String) -> Date? {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: raw) { return date }
        iso.formatOptions = [.withInternetDateTime]
        return iso.date(from: raw)
    }

    /// Web drops film rows that aren't http(s) links; so do we.
    nonisolated static func buildFilm(from videos: [VideoLink]) -> [PublicProfileData.FilmItem] {
        videos.map { PublicProfileData.FilmItem(title: $0.title, url: $0.url) }.filter { $0.linkURL != nil }
    }

    /// The same readings in the same order as web `buildPublicMetrics`: primary kinds, then verified
    /// readings, then newest.
    static func buildMetrics(from rows: [TemplateMetricRow]) -> [PublicProfileData.MetricEntry] {
        let sourced = SourcedReadings(rows)
        func rank(_ reading: SourcedReadings.Reading) -> Int {
            (sourced.primaryTypes.contains(reading.type) ? 0 : 10) + (reading.isVerified ? 0 : 1)
        }
        return sourced.chosen
            .sorted { lhs, rhs in
                rank(lhs) != rank(rhs) ? rank(lhs) < rank(rhs) : SourcedReadings.isNewer(lhs, than: rhs)
            }
            .prefix(SourcedReadings.maxShown)
            .map { reading in
                PublicProfileData.MetricEntry(
                    key: reading.type,
                    label: reading.def.label,
                    value: reading.value,
                    unit: reading.def.unit,
                    verified: reading.isVerified,
                    sourceAndDate: reading.sourceAndDate
                )
            }
    }

    /// Grade-level HS teams + travel/club teams, in that order — byte-parity
    /// with web `buildTeamHistory`. `contact` is always nil today: no
    /// reference-phone field exists on either platform yet.
    static func buildTeamHistory(from details: PlayerDetails?) -> [PublicProfileData.TeamHistoryEntry] {
        guard let details else { return [] }
        var out: [PublicProfileData.TeamHistoryEntry] = []
        let gradeFields: [(String?, String?, String)] = [
            (details.twelfthGradeTeam, details.twelfthGradeCoach, String(localized: "12th grade")),
            (details.eleventhGradeTeam, details.eleventhGradeCoach, String(localized: "11th grade")),
            (details.tenthGradeTeam, details.tenthGradeCoach, String(localized: "10th grade")),
            (details.ninthGradeTeam, details.ninthGradeCoach, String(localized: "9th grade"))
        ]
        for (name, coach, level) in gradeFields {
            let trimmed = name?.trimmingCharacters(in: .whitespaces) ?? ""
            guard !trimmed.isEmpty else { continue }
            out.append(.init(name: trimmed, level: level, coach: coach, contact: nil, years: nil))
        }
        for team in details.travelTeams ?? [] {
            let trimmed = team.name?.trimmingCharacters(in: .whitespaces) ?? ""
            guard !trimmed.isEmpty else { continue }
            out.append(.init(
                name: trimmed, level: String(localized: "Travel"), coach: team.coach,
                contact: nil, years: team.year.map(String.init)
            ))
        }
        return out
    }

    private func socialSection(from details: PlayerDetails?) -> PublicProfileData.SocialSection? {
        guard let details else { return nil }
        let section = PublicProfileData.SocialSection(
            twitterHandle: details.twitterHandle,
            instagramHandle: details.instagramHandle,
            tiktokHandle: details.tiktokHandle,
            facebookUrl: details.facebookUrl
        )
        return section.isEmpty ? nil : section
    }

    private func fetchSchoolsData() async -> [School] {
        guard let familyUnitId else { return [] }
        return (try? await schoolsService.fetchSchools(familyUnitId: familyUnitId)) ?? []
    }

    private func academicsSection(from details: PlayerDetails?) -> PublicProfileData.AcademicsSection? {
        guard let details else { return nil }
        return PublicProfileData.AcademicsSection(
            gpa: details.gpa,
            satScore: details.satScore,
            actScore: details.actScore,
            graduationYear: details.graduationYear,
            highSchool: details.highSchool,
            intendedMajor: details.intendedMajor,
            coreCourses: details.coreCourses
        )
    }

    private func credentialsRow(from details: PlayerDetails?) -> PublicProfileData.CredentialsRow? {
        guard let details else { return nil }
        return PublicProfileData.CredentialsRow(
            primarySport: details.primarySport,
            primaryPosition: details.primaryPosition,
            positions: details.positions,
            heightInches: details.heightInches,
            weightLbs: details.weightLbs,
            ncaaId: details.ncaaId,
            perfectGameId: details.perfectGameId,
            prepBaseballId: details.prepBaseballId,
            prepBaseballState: details.prepBaseballState,
            athleticNetId: details.athleticNetId,
            milesplitUrl: details.milesplitUrl,
            swimcloudId: details.swimcloudId,
            utrId: details.utrId,
            tennisRecruitingId: details.tennisRecruitingId,
            eliteProspectsId: details.eliteProspectsId,
            sportsrecruitsId: details.sportsrecruitsId,
            concept2Id: details.concept2Id,
            on3Url: details.on3Url,
            sports247Url: details.sports247Url
        )
    }

    private func apply(_ profile: PlayerProfile) {
        self.profile = profile
        loadError = nil
        loadServerMessage = nil
        if saveError == Self.notLoadedMessage { saveError = nil }
        bio = profile.bio ?? ""
        vanitySlug = profile.vanitySlug ?? ""
        isPublished = profile.isPublished
        headerColor = HeaderColor.from(profile.headerColor)
        lookingFor = profile.lookingFor ?? ""
        valuesTags = profile.valuesTags
        awards = profile.awards
        commitmentStatus = profile.commitmentStatus
        committedSchoolId = profile.committedSchoolId
        sections = profile.sectionConfig
        showAthletic = profile.showAthletic
    }

    @discardableResult
    private func retryAfterRefresh<T>(startedBy account: String?, _ op: () async throws -> T) async -> T? {
        do {
            _ = try await authManager.refreshSession()
            guard isSignedIn(as: account) else { return nil }
            return try await op()
        } catch {
            return nil
        }
    }
}
