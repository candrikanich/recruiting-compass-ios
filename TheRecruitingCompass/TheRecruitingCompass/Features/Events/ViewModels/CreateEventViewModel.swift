import Foundation
import Observation
import OSLog

private let logger = Logger(
  subsystem: "com.chrisandrikanich.TheRecruitingCompass",
  category: "CreateEventViewModel"
)

@Observable
@MainActor
final class CreateEventViewModel {

  nonisolated deinit {}

  // MARK: - State

  var formData = CreateEventData() {
    didSet {
      if formData.endDate != nil {
        isEndDateRemoved = false
      } else if oldValue.endDate != nil {
        isEndDateRemoved = true
      }
      if formData.endTime != nil {
        isEndTimeRemoved = false
      } else if oldValue.endTime != nil {
        isEndTimeRemoved = true
      }
    }
  }
  var schools: [SchoolSummary] = []

  /// The chosen school's name, for the School picker's VoiceOver value.
  var selectedSchoolName: String? {
    schools.first { $0.id == formData.schoolId }?.name
  }

  var isLoading = false
  var isSaving = false
  var isSavingSchool = false
  var errorMessage: String?

  /// Drives the error alert directly, without a view-local Binding(get:set:) wrapper.
  /// The add-school sheet shows its own: an alert from the form behind it would close the sheet.
  var isShowingError: Bool {
    get { errorMessage != nil && !showAddSchoolModal }
    set { if !newValue { errorMessage = nil } }
  }
  var validationErrors: [String: String] = [:]

  /// Fields that sit under "More details" and can be wrong, in form order.
  enum FoldedField: String, CaseIterable { case endDate, url }

  var isShowingMoreDetails = false

  var firstFoldedError: FoldedField? {
    FoldedField.allCases.first { validationErrors[$0.rawValue] != nil }
  }

  /// The end this form filled in itself. While the end still matches, it moves with the start: it's folded away,
  /// so a later start date would otherwise fail on a field the person never saw.
  private var filledInEndDate: Date?
  /// Taken off by hand, so a later start date must not bring it back.
  private var isEndDateRemoved = false
  private var isEndTimeRemoved = false
  private var filledInEndTime: Date?

  /// What the form opened with, when it came from a shared page or an email.
  private let draft: EventDraft?

  var isPrefilled: Bool { draft != nil }
  var dateChoices: [EventDateChoice] { draft?.dateChoices ?? [] }

  var hasUnsavedChanges: Bool {
    if let draft { return formData != draft.data }
    return formData.type != nil || !formData.name.isEmpty
  }

  /// The filled-in fields the user changed, by name, for usage counts. An end date that only followed the start isn't one.
  var editedFields: [String] {
    guard let before = draft?.data else { return [] }
    let now = formData
    let changes: [(name: String, isChanged: Bool)] = [
      ("type", now.type != before.type),
      ("name", now.name != before.name),
      ("start_date", now.startDate != before.startDate),
      ("end_date", now.endDate != before.endDate && now.endDate != filledInEndDate),
      ("place", [now.address, now.city, now.state] != [before.address, before.city, before.state]),
      ("cost", now.cost != before.cost),
      ("url", now.url != before.url)
    ]
    return changes.filter(\.isChanged).map(\.name)
  }

  // Modal state
  var showOtherSchoolModal = false
  var showAddSchoolModal = false
  var otherSchoolName = ""
  var newSchoolName = ""
  var newSchoolLocation = ""

  static let familyNotLoadedMessage = String(
    localized: "Your family account is still loading. Please wait a moment and try again."
  )

  // MARK: - Dependencies

  let writeGate = WriteGate()

  private var retryID = CreateEventRequest.newID()
  private let eventsService: any EventsManaging
  private let userId: String
  private let familyUnitId: String

  /// The one place an empty or whitespace family id is normalized to nil. Solo users, and taps before the
  /// family loads, have none; sending "" fails the uuid column with 22P02.
  private var resolvedFamilyUnitId: String? {
    FamilyUnitID.normalized(familyUnitId)
  }

  // MARK: - Computed Properties

  /// Labels of the required fields (Type, Name, Start date) that are still empty, in form order.
  var missingRequiredFields: [String] {
    var missing: [String] = []
    if formData.type == nil { missing.append(String(localized: "Event type")) }
    if formData.name.trimmingCharacters(in: .whitespaces).isEmpty { missing.append(String(localized: "Event name")) }
    if formData.startDate == nil { missing.append(String(localized: "Start date")) }
    return missing
  }

  /// Explains why Create is disabled; nil once every required field is filled.
  var submitHint: String? {
    let missing = missingRequiredFields
    guard !missing.isEmpty else { return nil }
    return String(localized: "Required to create: \(missing.joined(separator: ", "))")
  }

  var isSubmitDisabled: Bool {
    isSaving || !missingRequiredFields.isEmpty
  }

  var showGetDirections: Bool {
    !formData.address.isEmpty || !formData.city.isEmpty
  }

  // MARK: - Init

  init(eventsService: any EventsManaging, userId: String, familyUnitId: String, draft: EventDraft? = nil) {
    self.eventsService = eventsService
    self.userId = userId
    self.familyUnitId = familyUnitId
    self.draft = draft
    guard let draft else { return }
    formData = draft.data
    if draft.data.endDate == draft.data.startDate { filledInEndDate = draft.data.endDate }
    // Everything filled in has to be visible before it's saved.
    isShowingMoreDetails = true
  }

  // MARK: - School Loading

  func loadSchools() async {
    logger.debug("Loading schools for event form")
    guard let familyUnitId = resolvedFamilyUnitId else { return }
    isLoading = true
    defer { isLoading = false }

    do {
      schools = try await eventsService.fetchSchools(familyUnitId: familyUnitId)
      logger.info("Loaded \(self.schools.count) schools")
    } catch {
      logger.error("Failed to load schools: \(error.localizedDescription)")
      self.errorMessage = String(localized: "Failed to load schools. Please try again.")
    }
  }

  // MARK: - School Selection

  /// `location` only ever holds an unlisted school's name here, and no field shows it, so every new choice clears it.
  func handleSchoolSelection(_ id: String?) {
    formData.location = ""
    guard let id else {
      formData.schoolId = nil
      return
    }
    if id == "other" {
      formData.schoolId = nil
      showOtherSchoolModal = true
    } else if id == "add_new" {
      formData.schoolId = nil
      showAddSchoolModal = true
    } else if id == "none" {
      formData.schoolId = nil
    } else {
      formData.schoolId = id
    }
  }

  func handleOtherSchool() {
    let trimmed = otherSchoolName.trimmingCharacters(in: .whitespaces)
    guard !trimmed.isEmpty else { return }
    formData.location = trimmed
    showOtherSchoolModal = false
    otherSchoolName = ""
  }

  func saveNewSchool() async {
    let trimmedName = newSchoolName.trimmingCharacters(in: .whitespaces)
    guard !trimmedName.isEmpty else { return }

    // Mirrors web's "Family context not loaded": schools are family-scoped, so one without a family
    // would be invisible to every list that filters on family_unit_id.
    guard let familyUnitId = resolvedFamilyUnitId else {
      errorMessage = Self.familyNotLoadedMessage
      return
    }

    logger.debug("Creating new school: \(trimmedName)")
    let location = newSchoolLocation.trimmingCharacters(in: .whitespaces)

    isSavingSchool = true
    defer { isSavingSchool = false }

    // Not `blocksWrite()`: its notice hangs off the form behind this sheet.
    guard await !writeGate.isStillReadOnly() else {
      errorMessage = writeGate.noticeMessage
      return
    }

    do {
      let school = try await eventsService.createSchool(
        name: trimmedName,
        location: location.isEmpty ? nil : location,
        userId: userId,
        familyUnitId: familyUnitId
      )
      schools.append(school)
      schools.sort { $0.name < $1.name }
      formData.schoolId = school.id
      formData.location = ""
      showAddSchoolModal = false
      newSchoolName = ""
      newSchoolLocation = ""
      logger.info("New school created and selected: \(school.id)")
    } catch {
      logger.error("Failed to create school: \(error.localizedDescription)")
      self.errorMessage = await writeGate.explanation(for: error)
        ?? String(localized: "Failed to add school. Please try again.")
    }
  }

  // MARK: - Auto-populate Helpers

  func onStartDateChanged() {
    guard !isEndDateRemoved, formData.endDate == nil || formData.endDate == filledInEndDate else { return }
    formData.endDate = formData.startDate
    filledInEndDate = formData.endDate
  }

  func handleStartDateChanged(_ date: Date) {
    formData.startDate = date
    onStartDateChanged()
  }

  func choose(_ choice: EventDateChoice) {
    formData.startDate = choice.start
    formData.endDate = choice.end ?? choice.start
    filledInEndDate = choice.end == nil ? choice.start : nil
  }

  func isChosen(_ choice: EventDateChoice) -> Bool {
    formData.startDate == choice.start && formData.endDate == choice.end ?? choice.start
  }

  func onStartTimeChanged() {
    guard !isEndTimeRemoved, formData.endTime == nil || formData.endTime == filledInEndTime else { return }
    formData.endTime = formData.startTime.flatMap { Calendar.current.date(byAdding: .hour, value: 1, to: $0) }
    filledInEndTime = formData.endTime
    // Switching the start time off empties the end the form filled in, which isn't the person removing it.
    isEndTimeRemoved = false
  }

  func handleStartTimeChanged(_ time: Date?) {
    formData.startTime = time
    onStartTimeChanged()
  }

  // MARK: - Past midnight

  var rolledEndDay: String? { CreateEventRequest.rolledEndDay(of: formData) }

  /// What the end date control shows: the day that will be saved.
  var shownEndDate: Date? {
    guard rolledEndDay != nil, formData.endDate != nil else { return formData.endDate }
    return formData.startDate.flatMap { Calendar.current.date(byAdding: .day, value: 1, to: $0) }
  }

  // MARK: - Validation

  func validateForm() -> Bool {
    validationErrors = [:]

    if formData.type == nil {
      validationErrors["type"] = String(localized: "Event type is required")
    }

    if formData.name.trimmingCharacters(in: .whitespaces).isEmpty {
      validationErrors["name"] = String(localized: "Event name is required")
    }

    if formData.startDate == nil {
      validationErrors["startDate"] = String(localized: "Start date is required")
    }

    if let endDate = formData.endDate, let startDate = formData.startDate,
       endDate < startDate {
      validationErrors["endDate"] = String(localized: "End date must be after start date")
    }

    if !formData.url.isEmpty {
      let trimmed = formData.url.trimmingCharacters(in: .whitespaces)
      let hasValidScheme = trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://")
      if !hasValidScheme || URL(string: trimmed) == nil {
        validationErrors["url"] = String(localized: "Please enter a valid URL (e.g., https://...)")
      }
    }

    if firstFoldedError != nil { isShowingMoreDetails = true }
    return validationErrors.isEmpty
  }

  // MARK: - Submit

  func createEvent() async -> String? {
    guard !isLoading, !isSaving else { return nil }
    guard await !writeGate.blocksWrite() else { return nil }
    guard validateForm() else { return nil }
    guard let familyUnitId = resolvedFamilyUnitId else {
      errorMessage = Self.familyNotLoadedMessage
      return nil
    }

    logger.debug("Creating event: \(self.formData.name)")
    isSaving = true
    errorMessage = nil
    defer { isSaving = false }

    var request = CreateEventRequest.from(
      formData: formData,
      userId: userId,
      familyUnitId: familyUnitId
    )
    request.id = retryID
    do {
      let event = try await eventsService.createEvent(request)
      retryID = CreateEventRequest.newID()
      logger.info("Event created successfully: \(event.id)")

      // Invalidate EventsListViewModel's cached list (Phase 3.6) so the new
      // event appears immediately on next visit instead of waiting out the TTL.
      await InMemoryCache.shared.remove(forKey: ListCacheKeys.events(userId: userId))

      return event.id
    } catch {
      logger.error("Failed to create event: \(error.localizedDescription)")
      self.errorMessage = await createEventErrorMessage(for: error)
      return nil
    }
  }

  private func createEventErrorMessage(for error: Error) async -> String {
    if let subscriptionMessage = await writeGate.explanation(for: error) { return subscriptionMessage }
    if isPermissionDenied(error) {
      return String(localized: "You don't have permission to add events for this athlete.")
    }
    return userFacingMessage(for: error, fallback: String(localized: "Failed to create event. Please try again."))
  }

  // MARK: - Directions

  func getDirectionsURL() -> URL? {
    var parts: [String] = []
    if !formData.address.isEmpty { parts.append(formData.address) }
    if !formData.city.isEmpty { parts.append(formData.city) }
    if !formData.state.isEmpty { parts.append(formData.state) }

    let query = parts.joined(separator: ", ")
    guard !query.isEmpty,
          let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
      return nil
    }

    return URL(string: "maps://?q=\(encoded)")
  }

}
