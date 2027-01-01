import XCTest
import Helpers
@testable import TheRecruitingCompass

@MainActor
final class AccountProvisioningServiceTests: XCTestCase {
  nonisolated deinit {}
  var sut: AccountProvisioningService!
  var mockSupabaseManager: MockSupabaseManager!
  var mockPreferenceService: MockPreferenceService!

  override func setUp() {
    super.setUp()
    mockSupabaseManager = MockSupabaseManager()
    mockPreferenceService = MockPreferenceService()
    mockSupabaseManager.currentAuthUserIdResult = "user-1"
    sut = AccountProvisioningService(supabaseManager: mockSupabaseManager, preferenceService: mockPreferenceService)
  }

  override func tearDown() {
    sut = nil
    mockSupabaseManager = nil
    mockPreferenceService = nil
    super.tearDown()
  }

  func testNoOpWhenNoPendingMetadata() async {
    mockSupabaseManager.currentUserMetadataResult = [:]

    await sut.flushPendingOnboardingStep1(for: "user-1")

    XCTAssertEqual(mockPreferenceService.saveCallCount, 0)
  }

  func testNoOpWhenNoSession() async {
    mockSupabaseManager.currentUserMetadataResult = nil

    await sut.flushPendingOnboardingStep1(for: "user-1")

    XCTAssertEqual(mockPreferenceService.saveCallCount, 0)
  }

  func testFlushWritesPlayerDetailsAndLocation() async {
    mockSupabaseManager.currentUserMetadataResult = [
      "pending_graduation_year": .string("2028"),
      "pending_primary_sport": .string("Soccer"),
      "pending_gender": .string("female"),
      "pending_zip_code": .string("94105")
    ]

    await sut.flushPendingOnboardingStep1(for: "user-1")

    XCTAssertEqual(mockPreferenceService.savedPlayerDetails?.primarySport, "Soccer")
    XCTAssertEqual(mockPreferenceService.savedPlayerDetails?.graduationYear, 2028)
    XCTAssertEqual(mockPreferenceService.savedPlayerDetails?.gender, "female")
    XCTAssertEqual(mockPreferenceService.savedHomeLocation?.zip, "94105")
  }

  func testFlushSkipsLocationWriteWhenNoZip() async {
    mockSupabaseManager.currentUserMetadataResult = [
      "pending_graduation_year": .string("2028"),
      "pending_primary_sport": .string("Baseball")
    ]

    await sut.flushPendingOnboardingStep1(for: "user-1")

    XCTAssertNotNil(mockPreferenceService.savedPlayerDetails)
    XCTAssertNil(mockPreferenceService.savedHomeLocation)
  }

  func testIdempotentWhenPrimarySportAlreadySet() async {
    mockSupabaseManager.currentUserMetadataResult = [
      "pending_graduation_year": .string("2028"),
      "pending_primary_sport": .string("Soccer")
    ]
    mockPreferenceService.stubbedPlayerDetails = {
      var details = PlayerDetails.default
      details.primarySport = "Baseball"
      details.graduationYear = 2028
      return details
    }()

    await sut.flushPendingOnboardingStep1(for: "user-1")

    XCTAssertEqual(mockPreferenceService.saveCallCount, 0)
  }

  // Sport and grad year are independently idempotent: an already-set sport must not
  // block filling in a still-missing grad year (or vice versa).
  func testFillsInMissingGraduationYearWhenSportAlreadySet() async {
    mockSupabaseManager.currentUserMetadataResult = [
      "pending_graduation_year": .string("2028"),
      "pending_primary_sport": .string("Soccer")
    ]
    mockPreferenceService.stubbedPlayerDetails = {
      var details = PlayerDetails.default
      details.primarySport = "Baseball"
      return details
    }()

    await sut.flushPendingOnboardingStep1(for: "user-1")

    XCTAssertEqual(mockPreferenceService.savedPlayerDetails?.primarySport, "Baseball")
    XCTAssertEqual(mockPreferenceService.savedPlayerDetails?.graduationYear, 2028)
  }

  func testSwallowsErrorsWithoutThrowing() async {
    mockSupabaseManager.currentUserMetadataResult = [
      "pending_graduation_year": .string("2028"),
      "pending_primary_sport": .string("Soccer")
    ]
    mockPreferenceService.errorToThrow = AuthError.networkError("boom")

    // Must not throw or crash — sign-in/confirmation must succeed regardless.
    await sut.flushPendingOnboardingStep1(for: "user-1")
  }

  // A parent-invite signup may only pass sport (no grad year) or vice versa —
  // unlike self-signup step 1, which always collects both together. The flush
  // must not silently drop the field it does have (invite double-sport-prompt bug).
  func testFlushWritesSportOnlyWhenNoPendingGraduationYear() async {
    mockSupabaseManager.currentUserMetadataResult = [
      "pending_primary_sport": .string("Lacrosse")
    ]

    await sut.flushPendingOnboardingStep1(for: "user-1")

    XCTAssertEqual(mockPreferenceService.savedPlayerDetails?.primarySport, "Lacrosse")
    XCTAssertNil(mockPreferenceService.savedPlayerDetails?.graduationYear)
  }

  func testFlushWritesGraduationYearOnlyWhenNoPendingSport() async {
    mockSupabaseManager.currentUserMetadataResult = [
      "pending_graduation_year": .string("2029")
    ]

    await sut.flushPendingOnboardingStep1(for: "user-1")

    XCTAssertEqual(mockPreferenceService.savedPlayerDetails?.graduationYear, 2029)
    XCTAssertNil(mockPreferenceService.savedPlayerDetails?.primarySport)
  }

  func testIdempotentWhenGraduationYearAlreadySetAndOnlySportPending() async {
    mockSupabaseManager.currentUserMetadataResult = [
      "pending_primary_sport": .string("Lacrosse")
    ]
    mockPreferenceService.stubbedPlayerDetails = {
      var details = PlayerDetails.default
      details.primarySport = "Soccer"
      return details
    }()

    await sut.flushPendingOnboardingStep1(for: "user-1")

    XCTAssertEqual(mockPreferenceService.saveCallCount, 0)
  }

  // MARK: - Answers belong to the account that asked (ios#971)

  private func pendingAnswers() {
    mockSupabaseManager.currentUserMetadataResult = [
      "pending_primary_sport": .string("Soccer"),
      "pending_zip_code": .string("94105")
    ]
  }

  private func switchAccount() {
    mockSupabaseManager.currentAuthUserIdResult = "user-2"
  }

  func testAnswersAreReadAndSavedForTheAccountThatAsked() async {
    pendingAnswers()

    await sut.flushPendingOnboardingStep1(for: "USER-1")

    XCTAssertEqual(mockPreferenceService.fetchedUserIds, ["USER-1", "USER-1"])
    XCTAssertEqual(mockPreferenceService.savedUserIds, ["USER-1", "USER-1"])
  }

  func testAnswersStayWithTheirAccount_atTheStart() async {
    pendingAnswers()
    switchAccount()

    await sut.flushPendingOnboardingStep1(for: "user-1")

    XCTAssertTrue(mockPreferenceService.fetchedUserIds.isEmpty)
    XCTAssertEqual(mockPreferenceService.saveCallCount, 0)
  }

  func testNothingIsSavedWhenNobodyIsSignedIn() async {
    pendingAnswers()
    mockSupabaseManager.currentAuthUserIdResult = nil

    await sut.flushPendingOnboardingStep1(for: "user-1")

    XCTAssertEqual(mockPreferenceService.saveCallCount, 0)
  }

  func testAnswersStayWithTheirAccount_beforeTheFirstSave() async {
    pendingAnswers()
    mockPreferenceService.onFetch = { [self] category in
      if category == .location { switchAccount() }
    }

    await sut.flushPendingOnboardingStep1(for: "user-1")

    XCTAssertEqual(mockPreferenceService.savedCategories, [])
  }

  func testAnswersStayWithTheirAccount_betweenTheSaves() async {
    pendingAnswers()
    mockPreferenceService.onSave = { [self] _ in switchAccount() }

    await sut.flushPendingOnboardingStep1(for: "user-1")

    XCTAssertEqual(mockPreferenceService.savedCategories, [.location])
  }

  func testZipIsSavedBeforeTheSportThatMarksTheAnswersApplied() async {
    pendingAnswers()

    await sut.flushPendingOnboardingStep1(for: "user-1")

    XCTAssertEqual(mockPreferenceService.savedCategories, [.location, .player])
  }

  func testAFailedZipSaveLeavesTheSportPending() async {
    pendingAnswers()
    mockPreferenceService.saveErrorsByCategory[.location] = AuthError.networkError("boom")

    await sut.flushPendingOnboardingStep1(for: "user-1")

    XCTAssertNil(mockPreferenceService.savedPlayerDetails)
  }

  // MARK: - Signup zip when the other answers are already saved (ios#974)

  private func saveSportAndYear() {
    var details = PlayerDetails.default
    details.primarySport = "Soccer"
    details.graduationYear = 2028
    mockPreferenceService.stubbedPlayerDetails = details
  }

  private func pendingStepOne() {
    mockSupabaseManager.currentUserMetadataResult = [
      "pending_primary_sport": .string("Soccer"),
      "pending_graduation_year": .string("2028"),
      "pending_zip_code": .string("94105")
    ]
  }

  func testZipIsSavedWhenSportAndYearAreAlreadySet() async {
    pendingStepOne()
    saveSportAndYear()

    await sut.flushPendingOnboardingStep1(for: "user-1")

    XCTAssertEqual(mockPreferenceService.savedHomeLocation?.zip, "94105")
    XCTAssertEqual(mockPreferenceService.savedCategories, [.location])
  }

  func testAPendingZipAloneIsSaved() async {
    mockSupabaseManager.currentUserMetadataResult = ["pending_zip_code": .string("94105")]

    await sut.flushPendingOnboardingStep1(for: "user-1")

    XCTAssertEqual(mockPreferenceService.savedHomeLocation?.zip, "94105")
    XCTAssertEqual(mockPreferenceService.savedCategories, [.location])
  }

  func testAnEmptyPendingZipSavesNothing() async {
    mockSupabaseManager.currentUserMetadataResult = ["pending_zip_code": .string("")]

    await sut.flushPendingOnboardingStep1(for: "user-1")

    XCTAssertEqual(mockPreferenceService.savedCategories, [])
  }

  /// A row with nothing in it is a location the athlete emptied, not one never saved.
  func testAnEmptiedLocationIsNotFilledInAgain() async {
    pendingStepOne()
    saveSportAndYear()
    mockPreferenceService.stubbedHomeLocation = .default

    await sut.flushPendingOnboardingStep1(for: "user-1")

    XCTAssertEqual(mockPreferenceService.savedCategories, [])
  }

  func testASavedLocationSurvivesTheFirstSportSave() async {
    pendingStepOne()
    var location = HomeLocation.default
    location.zip = "10001"
    mockPreferenceService.stubbedHomeLocation = location

    await sut.flushPendingOnboardingStep1(for: "user-1")

    XCTAssertEqual(mockPreferenceService.savedCategories, [.player])
  }

  func testAFailedZipSaveIsTriedAgainAtTheNextSignIn() async {
    pendingStepOne()
    saveSportAndYear()
    mockPreferenceService.saveErrorsByCategory[.location] = AuthError.networkError("boom")
    await sut.flushPendingOnboardingStep1(for: "user-1")
    XCTAssertNil(mockPreferenceService.savedHomeLocation)

    mockPreferenceService.saveErrorsByCategory = [:]
    await sut.flushPendingOnboardingStep1(for: "user-1")

    XCTAssertEqual(mockPreferenceService.savedHomeLocation?.zip, "94105")
  }

  func testNothingIsWrittenWhenTheSavedLocationCannotBeRead() async {
    pendingStepOne()
    mockPreferenceService.errorsByCategory[.location] = AuthError.networkError("boom")

    await sut.flushPendingOnboardingStep1(for: "user-1")

    XCTAssertEqual(mockPreferenceService.savedCategories, [])
  }

  func testTheZipStaysWithItsAccountWhenSportAndYearAreAlreadySet() async {
    pendingStepOne()
    saveSportAndYear()
    mockPreferenceService.onFetch = { [self] category in
      if category == .location { switchAccount() }
    }

    await sut.flushPendingOnboardingStep1(for: "user-1")

    XCTAssertEqual(mockPreferenceService.savedCategories, [])
  }
}
