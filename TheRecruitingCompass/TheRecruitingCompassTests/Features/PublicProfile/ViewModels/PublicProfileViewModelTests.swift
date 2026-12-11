import XCTest
@testable import TheRecruitingCompass

@MainActor
final class PublicProfileViewModelTests: XCTestCase {
    nonisolated deinit {}

    private func makeProfile(
        published: Bool = false, slug: String? = nil,
        sectionConfig: [ProfileSection] = DefaultSectionOrder.keys.map { ProfileSection(key: $0, visible: true) }
    ) -> PlayerProfile {
        PlayerProfile(
            id: "p1", userId: "u1", familyUnitId: "f1", hashSlug: "ab12cd",
            vanitySlug: slug, isPublished: published, bio: "hi", headerColor: "blue",
            sectionConfig: sectionConfig,
            createdAt: "", updatedAt: ""
        )
    }

    func testLoadPopulatesEditorState() async {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile(published: true, slug: "jordan")
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        await vm.load()
        XCTAssertTrue(vm.isPublished)
        XCTAssertEqual(vm.vanitySlug, "jordan")
        XCTAssertEqual(vm.headerColor, .blue)
    }

    func testSaveSendsCurrentState() async {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile()
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        await vm.load()
        vm.isPublished = true
        vm.bio = "updated"
        await vm.save()
        XCTAssertEqual(mock.updatedPayloads.last?.isPublished, true)
        XCTAssertEqual(mock.updatedPayloads.last?.bio, "updated")
    }

    private func encodedKeys(_ payload: UpdateProfilePayload?) throws -> Set<String> {
        let data = try JSONEncoder().encode(try XCTUnwrap(payload))
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        return Set(object.keys)
    }

    func testSaveWithUnknownCommitmentStatus_omitsCommittedSchoolIdAndStatus() async throws {
        let mock = MockPublicProfileManaging()
        var profile = makeProfile()
        profile.commitmentStatus = .unknown
        profile.committedSchoolId = "school-1"
        mock.stubProfile = profile
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        await vm.load()
        vm.bio = "edited bio only"
        await vm.save()
        let keys = try encodedKeys(mock.updatedPayloads.last)
        XCTAssertFalse(keys.contains("committed_school_id"))
        XCTAssertFalse(keys.contains("commitment_status"))
        XCTAssertTrue(keys.contains("bio"))
    }

    func testSaveWithUncommittedStatus_stillClearsCommittedSchoolId() async throws {
        let mock = MockPublicProfileManaging()
        var profile = makeProfile()
        profile.commitmentStatus = .uncommitted
        profile.committedSchoolId = "school-1"
        mock.stubProfile = profile
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        await vm.load()
        await vm.save()
        XCTAssertTrue(try encodedKeys(mock.updatedPayloads.last).contains("committed_school_id"))
    }

    func testSaveMapsSlugTakenToError() async {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile()
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        await vm.load()
        mock.errorToThrow = PublicProfileAPIError.slugTaken
        vm.vanitySlug = "taken"
        await vm.save()
        XCTAssertNotNil(vm.slugError)
    }

    func testSaveWithReservedLocalSlugStillPersistsOtherFields() async {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile()
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        await vm.load()
        let payloadCountBefore = mock.updatedPayloads.count

        vm.vanitySlug = "admin"
        vm.isPublished = true
        vm.bio = "updated despite bad slug"
        await vm.save()

        XCTAssertEqual(mock.updatedPayloads.count, payloadCountBefore + 1)
        XCTAssertNotNil(vm.slugError)
        XCTAssertEqual(mock.updatedPayloads.last?.isPublished, true)
        XCTAssertEqual(mock.updatedPayloads.last?.bio, "updated despite bad slug")
        XCTAssertNil(mock.updatedPayloads.last?.vanitySlug)
    }

    private static let notLoadedMessage =
        "Your profile didn't load, so changes can't be saved. Reopen this screen to retry."

    func testSaveAfterFailedLoadSendsNothingAndShowsRetryMessage() async {
        let mock = MockPublicProfileManaging()
        mock.errorToThrow = PublicProfileAPIError.server(500)
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        await vm.load()
        mock.errorToThrow = nil
        vm.bio = "typed after a failed load"
        await vm.save()
        XCTAssertTrue(mock.attemptedPayloads.isEmpty)
        XCTAssertEqual(vm.saveError, Self.notLoadedMessage)
        XCTAssertNotEqual(vm.saveError, "Couldn't save changes. Please try again.")
    }

    func testToggleOnlySaveAfterFailedLoadSendsNothing() async {
        let mock = MockPublicProfileManaging()
        mock.errorToThrow = PublicProfileAPIError.server(500)
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        await vm.load()
        mock.errorToThrow = nil
        vm.isPublished = true
        vm.toggleSectionVisibility(.awards)
        await vm.save()
        XCTAssertTrue(mock.attemptedPayloads.isEmpty)
        XCTAssertEqual(vm.saveError, Self.notLoadedMessage)
    }

    func testFailedLoadShowsRetryStateInsteadOfEditor() async {
        let mock = MockPublicProfileManaging()
        mock.errorToThrow = PublicProfileAPIError.server(500)
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        XCTAssertEqual(vm.loadState, .loading)
        await vm.load()
        XCTAssertEqual(vm.loadState, .failed("Couldn't load your public profile. Please try again."))
    }

    func testFailedLoadWithNoProfileDataShowsRetryState() async {
        let mock = MockPublicProfileManaging()
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        await vm.load()
        XCTAssertEqual(vm.loadState, .failed("Couldn't load your public profile. Please try again."))
    }

    func testServerMessageOnLoadIsShownInRetryState() async {
        let mock = MockPublicProfileManaging()
        mock.errorToThrow = PublicProfileAPIError.serverMessage("Not authorized to edit this athlete's profile")
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        await vm.load()
        XCTAssertEqual(vm.loadState, .failed("Not authorized to edit this athlete's profile"))
    }

    func testRetryAfterFailedLoadShowsEditorWithStoredValues() async {
        let mock = MockPublicProfileManaging()
        mock.errorToThrow = PublicProfileAPIError.server(500)
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        await vm.load()
        mock.errorToThrow = nil
        mock.stubProfile = makeProfile(published: true)
        await vm.load()
        XCTAssertEqual(vm.loadState, .loaded)
        XCTAssertTrue(vm.isPublished)
    }

    func testFailedLoadKeepsMoreSpecificRefusalThanReopen() async {
        let mock = MockPublicProfileManaging()
        mock.errorToThrow = PublicProfileAPIError.serverMessage("Not authorized to edit this athlete's profile")
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        await vm.load()
        await vm.save()
        XCTAssertEqual(vm.saveError, "Not authorized to edit this athlete's profile")
        XCTAssertTrue(mock.attemptedPayloads.isEmpty)
    }

    func testSuccessfulLoadClearsRefusalFromSaveDuringLoad() async {
        let mock = MockPublicProfileManaging()
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        await vm.save()
        XCTAssertEqual(vm.saveError, Self.notLoadedMessage)
        mock.stubProfile = makeProfile()
        await vm.load()
        XCTAssertNil(vm.saveError)
    }

    func testSuccessfulLoadKeepsUnrelatedSaveError() async {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile()
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        await vm.load()
        mock.errorToThrow = PublicProfileAPIError.serverMessage("Not authorized")
        await vm.save()
        mock.errorToThrow = nil
        await vm.load()
        XCTAssertEqual(vm.saveError, "Not authorized")
    }

    func testFailedReloadOnLoadedViewModelKeepsEditorAndLoadedValues() async {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile(published: true)
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        await vm.load()
        mock.errorToThrow = PublicProfileAPIError.server(500)
        await vm.load()
        XCTAssertEqual(vm.loadState, .loaded)
        XCTAssertTrue(vm.isPublished)
    }

    func testUnauthorizedLoadWhoseRefreshFailsEndsInFailedState() async {
        let mock = MockPublicProfileManaging()
        mock.errorToThrow = PublicProfileAPIError.unauthorized
        let auth = MockAuthManager()
        auth.shouldThrowRefreshError = true
        let vm = PublicProfileViewModel(service: mock, authManager: auth)
        await vm.load()
        XCTAssertEqual(vm.loadState, .failed("Couldn't load your public profile. Please try again."))
    }

    func testRetryShowsLoadingWhileTheReloadIsInFlight() async {
        let gate = GatedProfileService(stub: makeProfile())
        let vm = PublicProfileViewModel(service: gate, authManager: MockAuthManager())
        await vm.load()
        XCTAssertEqual(vm.loadState, .failed("Couldn't load your public profile. Please try again."))
        gate.holdNextFetch = true
        let retry = Task { await vm.load() }
        for _ in 0..<2000 where !gate.isHolding { try? await Task.sleep(for: .milliseconds(5)) }
        XCTAssertTrue(gate.isHolding)
        XCTAssertEqual(vm.loadState, .loading)
        gate.release()
        await retry.value
        XCTAssertEqual(vm.loadState, .loaded)
    }

    func testContentStateMapsLoadStateToWhatTheScreenRenders() {
        func state(
            _ load: PublicProfileViewModel.LoadState, noProfile: Bool = false, configured: Bool = true
        ) -> PublicProfileViewModel.ContentState {
            PublicProfileViewModel.contentState(
                hasNoEditableProfile: noProfile, isConfigured: configured, loadState: load
            )
        }
        XCTAssertEqual(state(.loading), .loading)
        XCTAssertEqual(state(.failed("x")), .failed("x"))
        XCTAssertEqual(state(.loaded), .editor)
        XCTAssertEqual(state(.failed("x"), noProfile: true), .selectAthlete)
        XCTAssertEqual(state(.loaded, configured: false), .unconfigured)
        XCTAssertEqual(state(.failed("x"), configured: false), .unconfigured)
    }

    func testParentWithNoSelectedAthleteSeesSelectAthleteContent() {
        let vm = makeVM(MockPublicProfileManaging(), userId: "parent-1", role: .parent, target: nil)
        XCTAssertEqual(vm.contentState, .selectAthlete)
    }

    func testFailedLoadNeverMapsToEditorContent() async {
        let mock = MockPublicProfileManaging()
        mock.errorToThrow = PublicProfileAPIError.server(500)
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        await vm.load()
        XCTAssertNotEqual(vm.contentState, .editor)
    }

    func testFlushAfterFailedLoadSendsNothing() async {
        let mock = MockPublicProfileManaging()
        mock.errorToThrow = PublicProfileAPIError.server(500)
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        await vm.load()
        vm.scheduleDebouncedSave(.bio, delay: .seconds(60))
        await vm.flushPendingSaves()
        XCTAssertTrue(mock.attemptedPayloads.isEmpty)
    }

    func testSaveSurfacesServerErrorMessage() async {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile()
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        await vm.load()
        mock.errorToThrow = PublicProfileAPIError.server(500)
        await vm.save()
        XCTAssertNotNil(vm.saveError)
    }

    func testSaveSurfacesNotMemberErrorMessage() async {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile()
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        await vm.load()
        mock.errorToThrow = PublicProfileAPIError.notMember
        await vm.save()
        XCTAssertNotNil(vm.saveError)
    }

    func testSaveClearsPreviousSaveErrorOnSuccess() async {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile()
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        await vm.load()
        mock.errorToThrow = PublicProfileAPIError.server(500)
        await vm.save()
        XCTAssertNotNil(vm.saveError)
        mock.errorToThrow = nil
        await vm.save()
        XCTAssertNil(vm.saveError)
    }

    func testAssembleCardLooksUpTargetNameWhenNotSelf() async {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile()

        let authManager = MockAuthManager()
        authManager.setMockUser(User(
            id: "parent-1", email: "parent@example.com", emailConfirmedAt: nil,
            fullName: "Parent Smith", createdAt: "", updatedAt: "", role: nil, dateOfBirth: nil
        ))

        let photoService = MockProfilePhotoService()
        photoService.stubbedFullName = "Athlete Smith"

        let vm = PublicProfileViewModel(
            service: mock,
            authManager: authManager,
            targetUserId: "athlete-9",
            preferenceService: MockPreferenceService(),
            schoolsService: MockSchoolsService(),
            videoLinksService: MockVideoLinksService(),
            photoService: photoService,
            performanceService: MockPerformanceService()
        )
        await vm.load()
        await vm.assembleCard()

        XCTAssertEqual(vm.cardData?.playerName, "Athlete Smith")
        XCTAssertEqual(photoService.lastFullNameUserId, "athlete-9")
    }

    func testValidateSlugFlagsReserved() async {
        let mock = MockPublicProfileManaging()
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        vm.vanitySlug = "admin"
        vm.validateSlug()
        XCTAssertNotNil(vm.slugError)
    }

    func testAssembleCardGatesSectionsOnLiveToggles() async {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile(sectionConfig: [
            ProfileSection(key: .metrics, visible: true),
            ProfileSection(key: .film, visible: true),
            ProfileSection(key: .academics, visible: true),
            ProfileSection(key: .values, visible: true),
            ProfileSection(key: .teamHistory, visible: false),
            ProfileSection(key: .awards, visible: true)
        ])

        let authManager = MockAuthManager()
        authManager.setMockUser(User(
            id: "u1", email: "jordan@example.com", emailConfirmedAt: nil,
            fullName: "Jordan Smith", createdAt: "", updatedAt: "", role: nil, dateOfBirth: nil
        ))

        let preferenceService = MockPreferenceService()
        preferenceService.stubbedPlayerDetails = PlayerDetails(
            graduationYear: 2027, highSchool: "Central High", gpa: 3.8, satScore: 1300,
            twelfthGradeTeam: "Central HS Varsity", twelfthGradeCoach: "Coach Lee"
        )

        let videoLinksService = MockVideoLinksService()
        videoLinksService.links = [
            VideoLink(
                id: "v1", userId: "u1", familyUnitId: "f1", platform: .youtube,
                url: "https://youtube.com/x", title: "Highlights", position: 0,
                healthStatus: .unknown, lastHealthCheck: nil, createdAt: nil, updatedAt: nil
            )
        ]

        let schoolsService = MockSchoolsService()
        schoolsService.stubbedSchools = [makeSchool(id: "s1", name: "State U")]

        let photoService = MockProfilePhotoService()
        photoService.stubbedCurrentURL = "https://example.com/p.jpg"

        let performanceService = MockPerformanceService()
        performanceService.mockMetrics = [
            performanceService.createTestMetric(metricType: .battingAvg, value: 0.41, verified: true)
        ]

        let vm = PublicProfileViewModel(
            service: mock,
            authManager: authManager,
            familyUnitId: "family-1",
            preferenceService: preferenceService,
            schoolsService: schoolsService,
            videoLinksService: videoLinksService,
            photoService: photoService,
            performanceService: performanceService
        )
        await vm.load()
        XCTAssertFalse(vm.isSectionVisible(.teamHistory)) // sanity: live section came from the loaded profile

        await vm.assembleCard()

        XCTAssertEqual(vm.cardData?.playerName, "Jordan Smith")
        XCTAssertEqual(vm.cardData?.photoUrl, "https://example.com/p.jpg")
        XCTAssertEqual(vm.cardData?.academics?.highSchool, "Central High")
        XCTAssertNil(vm.cardData?.teamHistory) // gated off: team_history section is hidden
        XCTAssertEqual(vm.cardData?.film?.first?.title, "Highlights")
        XCTAssertEqual(vm.cardData?.metrics?.first?.value, ".410")
    }

    // MARK: - Athletic details and social links (web#2114)

    private func makeCardVM(showAthletic: Bool) async -> PublicProfileViewModel {
        let mock = MockPublicProfileManaging()
        var profile = makeProfile()
        profile.showAthletic = showAthletic
        mock.stubProfile = profile
        let authManager = MockAuthManager()
        authManager.setMockUser(User(
            id: "u1", email: "jordan@example.com", emailConfirmedAt: nil,
            fullName: "Jordan Smith", createdAt: "", updatedAt: "", role: nil, dateOfBirth: nil
        ))
        let preferenceService = MockPreferenceService()
        preferenceService.stubbedPlayerDetails = PlayerDetails(
            primarySport: "Baseball", primaryPosition: "SS", twitterHandle: "jordan_ss", instagramHandle: "jordan.ss"
        )
        let vm = PublicProfileViewModel(
            service: mock, authManager: authManager, familyUnitId: "family-1",
            preferenceService: preferenceService, schoolsService: MockSchoolsService(),
            videoLinksService: MockVideoLinksService(), photoService: MockProfilePhotoService(),
            performanceService: MockPerformanceService()
        )
        await vm.load()
        return vm
    }

    func testLoadPopulatesShowAthleticFromProfile() async {
        let hidden = await makeCardVM(showAthletic: false)
        XCTAssertFalse(hidden.showAthletic)
        let shown = await makeCardVM(showAthletic: true)
        XCTAssertTrue(shown.showAthletic)
    }

    func testAssembleCardHidesSocialAndCredentialsWhenAthleticOff() async {
        let vm = await makeCardVM(showAthletic: false)
        await vm.assembleCard()
        XCTAssertNil(vm.cardData?.social)
        XCTAssertNil(vm.cardData?.credentials)
    }

    func testAssembleCardShowsSocialAndCredentialsWhenAthleticOn() async {
        let vm = await makeCardVM(showAthletic: true)
        await vm.assembleCard()
        XCTAssertEqual(vm.cardData?.social?.twitterHandle, "jordan_ss")
        XCTAssertEqual(vm.cardData?.credentials?.primaryPosition, "SS")
    }

    func testAthleticToggleIsLiveInPreviewWithoutSaving() async {
        let vm = await makeCardVM(showAthletic: true)
        vm.showAthletic = false
        await vm.assembleCard()
        XCTAssertNil(vm.cardData?.social)
    }

    func testSaveSendsShowAthletic() async throws {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile()
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        await vm.load()
        vm.showAthletic = false
        await vm.save()
        let data = try JSONEncoder().encode(try XCTUnwrap(mock.updatedPayloads.last))
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["show_athletic"] as? Bool, false)
    }

    func testToggleSectionVisibilityFlipsSingleKey() async {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile()
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        await vm.load()
        XCTAssertTrue(vm.isSectionVisible(.awards))
        vm.toggleSectionVisibility(.awards)
        XCTAssertFalse(vm.isSectionVisible(.awards))
    }

    func testMoveSectionsReordersArray() async {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile()
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        await vm.load()
        XCTAssertEqual(vm.sections.first?.key, .metrics)
        vm.moveSections(fromOffsets: IndexSet(integer: 0), toOffset: vm.sections.count)
        XCTAssertNotEqual(vm.sections.first?.key, .metrics)
    }

    func testAddAndRemoveValueTag() {
        let mock = MockPublicProfileManaging()
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        vm.addValueTag("Academics")
        XCTAssertEqual(vm.valuesTags, ["Academics"])
        vm.removeValueTag("Academics")
        XCTAssertTrue(vm.valuesTags.isEmpty)
    }

    func testValueTagCapAtTwelve() {
        let mock = MockPublicProfileManaging()
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        for index in 0..<12 { vm.addValueTag("tag\(index)") }
        vm.addValueTag("overflow")
        XCTAssertEqual(vm.valuesTags.count, 12)
    }

    func testAddAndRemoveAward() {
        let mock = MockPublicProfileManaging()
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager())
        vm.addAward(title: "All-Conference", year: 2026)
        XCTAssertEqual(vm.awards.first?.title, "All-Conference")
        vm.removeAward(vm.awards[0])
        XCTAssertTrue(vm.awards.isEmpty)
    }

    func testBuildMetricsDedupesByTypeKeepingNewest() {
        let older = PerformanceMetric(
            id: "1", userId: "u1", metricType: .exitVelo, value: 85, unit: "mph",
            recordedDate: Date(), eventId: nil, verified: false, notes: nil,
            createdAt: Date(timeIntervalSince1970: 100), updatedAt: Date(timeIntervalSince1970: 100)
        )
        let newer = PerformanceMetric(
            id: "2", userId: "u1", metricType: .exitVelo, value: 91, unit: "mph",
            recordedDate: Date(), eventId: nil, verified: true, notes: nil,
            createdAt: Date(timeIntervalSince1970: 200), updatedAt: Date(timeIntervalSince1970: 200)
        )
        let entries = PublicProfileViewModel.buildMetrics(from: [older, newer])
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries.first?.value, "91.0")
        XCTAssertTrue(entries.first?.verified ?? false)
    }

    func testBuildMetricsCapsAtSixRankingPrimaryVerifiedFirst() {
        var rows: [PerformanceMetric] = []
        for index in 0..<8 {
            let key: String = "metric_\(index)"
            let value: Double = Double(index)
            let isVerified: Bool = index == 0
            let isPrimary: Bool = index == 1
            let created: Date = Date(timeIntervalSince1970: Double(index))
            let row = PerformanceMetric(
                id: "\(index)", userId: "u1", metricType: MetricType(rawValue: key),
                value: value, unit: "", recordedDate: Date(), eventId: nil,
                verified: isVerified, notes: nil, isPrimary: isPrimary,
                createdAt: created, updatedAt: Date()
            )
            rows.append(row)
        }
        let entries = PublicProfileViewModel.buildMetrics(from: rows)
        XCTAssertEqual(entries.count, 6)
        XCTAssertEqual(entries.first?.key, "metric_1") // isPrimary ranks first
    }

    func testBuildTeamHistoryIncludesGradeTeamsAndTravelTeams() {
        var details = PlayerDetails()
        details.twelfthGradeTeam = "Central HS Varsity"
        details.twelfthGradeCoach = "Coach Lee"
        details.travelTeams = [TravelTeam(year: 2025, name: "Elite Travel", coach: "Coach Diaz")]

        let entries = PublicProfileViewModel.buildTeamHistory(from: details)
        XCTAssertEqual(entries.count, 2)
        XCTAssertEqual(entries[0].name, "Central HS Varsity")
        XCTAssertEqual(entries[0].level, "12th Grade")
        XCTAssertNil(entries[0].contact)
        XCTAssertEqual(entries[1].name, "Elite Travel")
        XCTAssertEqual(entries[1].level, "Travel")
    }

    private func makeSchool(id: String, name: String) -> School {
        School(
            id: id, userId: "u1", name: name, location: nil, city: nil, state: nil,
            division: nil, conference: nil, ranking: nil, isFavorite: false, website: nil,
            faviconUrl: nil, twitterHandle: nil, instagramHandle: nil, ncaaId: nil,
            status: "active", statusChangedAt: nil, notes: nil, pros: [], cons: [],
            offerDetails: nil, academicInfo: nil, amenities: nil, coachingPhilosophy: nil,
            coachingStyle: nil, recruitingApproach: nil, communicationStyle: nil,
            successMetrics: nil, familyUnitId: "family-1",
            createdBy: nil, updatedBy: nil, createdAt: "2025-01-01T00:00:00Z",
            updatedAt: "2025-01-01T00:00:00Z"
        )
    }

    // MARK: - Guardian-linked-signup lock (COPPA-adjacent)

    private func authedMockAuthManager() -> MockAuthManager {
        let mgr = MockAuthManager()
        mgr.setMockSession(Session(
            accessToken: "test-token", tokenType: "bearer", expiresIn: 3600,
            expiresAt: Int(Date().timeIntervalSince1970) + 3600, refreshToken: "refresh",
            user: User(id: "u1", email: "player@example.com", emailConfirmedAt: nil,
                       fullName: "Test Player", createdAt: "2026-01-01T00:00:00Z",
                       updatedAt: "2026-01-01T00:00:00Z", role: .player, dateOfBirth: nil)))
        return mgr
    }

    func testRefreshGuardianStatusSetsIsGuardianPending() async {
        let mock = MockPublicProfileManaging()
        let guardian = MockGuardianService()
        guardian.mockStatus = GuardianStatus(locked: true, guardianEmailMasked: "j***@x.com", expiresAt: nil, status: "pending")
        let vm = PublicProfileViewModel(service: mock, authManager: authedMockAuthManager(), guardianService: guardian)

        await vm.refreshGuardianStatus()

        XCTAssertTrue(vm.isGuardianPending)
    }

    func testRefreshGuardianStatusNotPendingWhenConfirmed() async {
        let mock = MockPublicProfileManaging()
        let guardian = MockGuardianService()
        guardian.mockStatus = GuardianStatus(locked: false, guardianEmailMasked: nil, expiresAt: nil, status: "claimed")
        let vm = PublicProfileViewModel(service: mock, authManager: authedMockAuthManager(), guardianService: guardian)

        await vm.refreshGuardianStatus()

        XCTAssertFalse(vm.isGuardianPending)
    }

    func testRefreshGuardianStatusFailsOpenOnError() async {
        let mock = MockPublicProfileManaging()
        let guardian = MockGuardianService()
        guardian.shouldThrowFetchStatusError = true
        let vm = PublicProfileViewModel(service: mock, authManager: authedMockAuthManager(), guardianService: guardian)

        await vm.refreshGuardianStatus()

        XCTAssertFalse(vm.isGuardianPending, "A failed status check must never fabricate a publish lock")
    }

    // MARK: - Parent edits the selected athlete (ios#360)

    private func authManager(userId: String, role: UserRole?) -> MockAuthManager {
        let mgr = MockAuthManager()
        mgr.setMockUser(User(
            id: userId, email: "x@example.com", emailConfirmedAt: nil, fullName: "X",
            createdAt: "", updatedAt: "", role: role, dateOfBirth: nil
        ))
        mgr.setMockSession(Session(
            accessToken: "tok", tokenType: "bearer", expiresIn: 3600,
            expiresAt: Int(Date().timeIntervalSince1970) + 3600, refreshToken: "r",
            user: User(id: userId, email: "x@example.com", emailConfirmedAt: nil, fullName: "X",
                       createdAt: "", updatedAt: "", role: role, dateOfBirth: nil)))
        return mgr
    }

    private func makeVM(
        _ mock: MockPublicProfileManaging, userId: String, role: UserRole?, target: String?
    ) -> PublicProfileViewModel {
        PublicProfileViewModel(
            service: mock, authManager: authManager(userId: userId, role: role), targetUserId: target
        )
    }

    func testParentLoadAndSaveSendSelectedAthleteId() async {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile()
        let vm = makeVM(mock, userId: "parent-1", role: .parent, target: "athlete-A")
        await vm.load()
        await vm.save()
        XCTAssertEqual(mock.fetchedAthleteIds, ["athlete-A"])
        XCTAssertEqual(mock.updatedPayloads.first?.athleteId, "athlete-A")
    }

    func testParentLoadRetryAfterTokenRefreshStillSendsSelectedAthleteId() async {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile()
        mock.errorToThrowOnce = PublicProfileAPIError.unauthorized
        let vm = makeVM(mock, userId: "parent-1", role: .parent, target: "athlete-A")
        await vm.load()
        XCTAssertEqual(mock.fetchedAthleteIds, ["athlete-A", "athlete-A"])
    }

    func testParentSaveRetryAfterTokenRefreshStillSendsSelectedAthleteId() async {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile()
        let vm = makeVM(mock, userId: "parent-1", role: .parent, target: "athlete-A")
        await vm.load()
        mock.errorToThrowOnce = PublicProfileAPIError.unauthorized
        await vm.save()
        XCTAssertEqual(mock.attemptedPayloads.map(\.athleteId), ["athlete-A", "athlete-A"])
        XCTAssertEqual(mock.updatedPayloads.map(\.athleteId), ["athlete-A"])
    }

    func testEditsStayPinnedToTheAthleteTheyWereMadeFor() async {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile()
        let vmA = makeVM(mock, userId: "parent-1", role: .parent, target: "athlete-A")
        let vmB = makeVM(mock, userId: "parent-1", role: .parent, target: "athlete-B")
        await vmA.load()
        vmA.bio = "edited for A"
        await vmB.load()  // switcher moves to B before A's debounced save fires
        await vmA.save()
        XCTAssertEqual(mock.updatedPayloads.map(\.athleteId), ["athlete-A"])
    }

    func testPlayerOmitsAthleteId() async {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile()
        let vm = makeVM(mock, userId: "u1", role: .player, target: "u1")
        await vm.load()
        await vm.save()
        XCTAssertEqual(mock.fetchedAthleteIds, [nil])
        XCTAssertNil(mock.updatedPayloads.first?.athleteId)
    }

    func testParentWithoutSelectedAthleteNeverTouchesOwnRow() async {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile()
        let vm = makeVM(mock, userId: "parent-1", role: .parent, target: "parent-1")
        await vm.load()
        await vm.save()
        XCTAssertTrue(mock.fetchedAthleteIds.isEmpty)
        XCTAssertTrue(mock.updatedPayloads.isEmpty)
        XCTAssertNotNil(vm.saveError)
    }

    func testSaveShowsServerMessage() async {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile()
        let vm = makeVM(mock, userId: "parent-1", role: .parent, target: "athlete-A")
        await vm.load()
        mock.errorToThrow = PublicProfileAPIError.serverMessage("Not authorized to edit this athlete's profile")
        await vm.save()
        XCTAssertEqual(vm.saveError, "Not authorized to edit this athlete's profile")
    }

    func testParentWithoutSelectedAthleteHasNoEditableProfile() {
        let mock = MockPublicProfileManaging()
        XCTAssertTrue(makeVM(mock, userId: "p", role: .parent, target: nil).hasNoEditableProfile)
        XCTAssertTrue(makeVM(mock, userId: "p", role: .parent, target: "p").hasNoEditableProfile)
        XCTAssertFalse(makeVM(mock, userId: "p", role: .parent, target: "a").hasNoEditableProfile)
        XCTAssertFalse(makeVM(mock, userId: "u", role: .player, target: "u").hasNoEditableProfile)
    }

    func testDebouncedSaveClearsItselfAfterFiring() async throws {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile()
        let vm = makeVM(mock, userId: "parent-1", role: .parent, target: "athlete-A")
        await vm.load()
        vm.scheduleDebouncedSave(.bio, delay: .milliseconds(10))
        XCTAssertTrue(vm.hasPendingDebouncedSave)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertFalse(vm.hasPendingDebouncedSave)
        XCTAssertEqual(mock.updatedPayloads.count, 1)
        await vm.flushPendingSaves()
        XCTAssertEqual(mock.updatedPayloads.count, 1, "flush after a fired save must not re-send")
    }

    func testFlushSavesPendingEditToPinnedAthlete() async {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile()
        let vm = makeVM(mock, userId: "parent-1", role: .parent, target: "athlete-A")
        await vm.load()
        vm.scheduleDebouncedSave(.lookingFor, delay: .seconds(60))
        await vm.flushPendingSaves()
        XCTAssertEqual(mock.updatedPayloads.map(\.athleteId), ["athlete-A"])
        XCTAssertFalse(vm.hasPendingDebouncedSave)
    }
}

/// Fails the first fetch; a later fetch can be held in flight until `release()`.
private final class GatedProfileService: PublicProfileManaging, @unchecked Sendable {
    private let stub: PlayerProfile
    private var calls = 0
    private var continuation: CheckedContinuation<Void, Never>?
    var holdNextFetch = false
    private(set) var isHolding = false

    init(stub: PlayerProfile) { self.stub = stub }

    func fetchProfile(athleteId: String?, accessToken: String?) async throws -> PlayerProfile? {
        calls += 1
        if calls == 1 { throw PublicProfileAPIError.server(500) }
        if holdNextFetch {
            await withCheckedContinuation {
                continuation = $0
                isHolding = true
            }
        }
        return stub
    }

    func release() { continuation?.resume(); continuation = nil }

    func updateProfile(_ payload: UpdateProfilePayload, accessToken: String?) async throws {}
    func fetchTrackingLink(
        coachId: String, athleteId: String?, accessToken: String?
    ) async throws -> ProfileTrackingLink? { nil }
    func createTrackingLink(
        coachId: String, athleteId: String?, accessToken: String?
    ) async throws -> ProfileTrackingLink {
        throw PublicProfileAPIError.notConfigured
    }
}
