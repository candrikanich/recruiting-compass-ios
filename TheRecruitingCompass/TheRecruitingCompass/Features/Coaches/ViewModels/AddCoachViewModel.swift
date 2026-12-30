//
//  AddCoachViewModel.swift
//  TheRecruitingCompass
//
//  Created on 2026-02-10
//  Phase 3: ViewModel - Form state management and submission logic
//

import Foundation
import Observation
import OSLog
import SwiftUI

private let logger = Logger(
  subsystem: "com.chrisandrikanich.TheRecruitingCompass",
  category: "AddCoachViewModel"
)

@Observable
@MainActor
final class AddCoachViewModel {

  nonisolated deinit {}

  // MARK: - State

  var formState = CoachFormState() {
    didSet { clearCorrectedErrors() }
  }
  var formErrors = CoachFormErrors.empty
  var schools: [School] = []
  var isLoadingSchools = false
  var isSubmitting = false
  let writeGate = WriteGate()
  /// Counts saves stopped by a field check, so the form can move to the problem each time.
  private(set) var refusedSaves = 0
  var submitError: String?

  /// Drives the error alert directly, without a view-local Binding(get:set:) wrapper.
  var isShowingError: Bool {
    get { submitError != nil }
    set { if !newValue { submitError = nil } }
  }

  // MARK: - Dependencies

  private var retryID = CoachCreateRequest.newID()
  private let coachesService: CoachesManaging
  private let familyUnitId: String?
  private let userId: String
  private let preselectedSchoolId: String?
  private let locksPreselectedSchool: Bool
  private let findAthleticsSite: FindAthleticsSite
  /// By school, so a late answer never lands on another one.
  private var foundAthleticsSites: [String: String] = [:]

  typealias FindAthleticsSite = @Sendable @MainActor (_ name: String, _ city: String?) async throws -> String?
  nonisolated(unsafe) private let announcer: AccessibilityAnnouncing

  // MARK: - Computed Properties

  var isFormVisible: Bool {
    formState.isSchoolSelected
  }

  var isSchoolLocked: Bool { locksPreselectedSchool && preselectedSchoolId != nil }

  var selectedSchool: School? { schools.first { $0.id == formState.selectedSchoolId } }

  /// Where the chosen school lists its coaches, as far as we know.
  var coachSource: CoachSourceLink? {
    selectedSchool.flatMap { CoachSourceLink(school: $0, lookedUpAthletics: foundAthleticsSites[$0.id]) }
  }

  var isSubmitDisabled: Bool {
    isSubmitting || formErrors.hasErrors || !formState.isSubmittable
  }

  var submitButtonTitle: String {
    isSubmitting ? String(localized: "Adding...") : String(localized: "Add coach")
  }

  // MARK: - Init

  nonisolated init(
    coachesService: CoachesManaging,
    familyUnitId: String?,
    userId: String,
    announcer: AccessibilityAnnouncing,
    preselectedSchoolId: String? = nil,
    locksPreselectedSchool: Bool = true,
    findAthleticsSite: @escaping FindAthleticsSite = {
      try await SchoolMetadataLookup.live.athleticsSite(name: $0, city: $1)
    }
  ) {
    self.coachesService = coachesService
    self.familyUnitId = familyUnitId
    self.userId = userId
    self.announcer = announcer
    self.preselectedSchoolId = preselectedSchoolId
    self.locksPreselectedSchool = locksPreselectedSchool
    self.findAthleticsSite = findAthleticsSite
  }

  /// Convenience initializer with default announcer
  convenience init(
    coachesService: CoachesManaging,
    familyUnitId: String?,
    userId: String,
    preselectedSchoolId: String? = nil,
    locksPreselectedSchool: Bool = true,
    findAthleticsSite: @escaping FindAthleticsSite = {
      try await SchoolMetadataLookup.live.athleticsSite(name: $0, city: $1)
    }
  ) {
    self.init(
      coachesService: coachesService,
      familyUnitId: familyUnitId,
      userId: userId,
      announcer: AccessibilityAnnouncer(),
      preselectedSchoolId: preselectedSchoolId,
      locksPreselectedSchool: locksPreselectedSchool,
      findAthleticsSite: findAthleticsSite
    )
  }

  // MARK: - Validation Lookup Table

  private typealias FieldValidation = (String) -> String?
  private typealias ErrorSetter = (inout CoachFormErrors, String?) -> Void

  private let fieldValidators: [PartialKeyPath<CoachFormState>: (
    validator: FieldValidation,
    setError: ErrorSetter
  )] = [
    \CoachFormState.firstName: (FieldValidator.validateFirstName, { $0.firstName = $1 }),
    \CoachFormState.lastName: (FieldValidator.validateLastName, { $0.lastName = $1 }),
    \CoachFormState.email: (FieldValidator.validateEmail, { $0.email = $1 }),
    \CoachFormState.phone: (FieldValidator.validatePhone, { $0.phone = $1 }),
    \CoachFormState.twitterHandle: (FieldValidator.validateTwitterHandle, { $0.twitterHandle = $1 }),
    \CoachFormState.instagramHandle: (FieldValidator.validateInstagramHandle, { $0.instagramHandle = $1 }),
    \CoachFormState.notes: (FieldValidator.validateNotes, { $0.notes = $1 })
  ]

  // MARK: - Actions

  /// Loads the user's tracked schools for the school picker
  func loadSchools() async {
    guard !isLoadingSchools else {
      logger.debug("Already loading schools, skipping duplicate request")
      return
    }

    guard let familyUnitId = FamilyUnitID.normalized(familyUnitId) else {
      submitError = FamilyUnitID.MissingError.missing.errorDescription
      return
    }

    logger.debug("Loading schools for family unit: \(familyUnitId)")
    isLoadingSchools = true
    submitError = nil
    defer { isLoadingSchools = false }

    do {
      schools = try await coachesService.fetchSchools(familyUnitId: familyUnitId)
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
      logger.info("Loaded \(self.schools.count) schools")

      if schools.isEmpty {
        logger.warning("No schools found for family unit")
      }

      if formState.selectedSchoolId == nil, let preselectedSchoolId,
         schools.contains(where: { $0.id == preselectedSchoolId }) {
        formState.selectedSchoolId = preselectedSchoolId
        logger.debug("Pre-selected school: \(preselectedSchoolId)")
      }
    } catch {
      logger.error("Failed to load schools: \(error.localizedDescription)")
      submitError = "Failed to load schools. Please try again."
    }
  }

  /// Schools added during setup have no athletics address yet. Optional: a failure only means no link.
  func findMissingAthleticsSite() async {
    guard let school = selectedSchool, foundAthleticsSites[school.id] == nil,
          CoachSourceLink.webAddress(school.athleticsUrl) == nil else { return }
    do {
      foundAthleticsSites[school.id] = try await findAthleticsSite(school.name, school.lookupCity)
    } catch {
      logger.debug("Athletics site lookup failed: \(error.localizedDescription)")
    }
  }

  /// Reloads the picker after a school was added from this form, and chooses it.
  func useNewSchool(_ school: School) async {
    await loadSchools()
    // The school is saved even if the reload failed; without it here, people would add it again.
    if !schools.contains(where: { $0.id == school.id }) { schools.append(school) }
    formState.selectedSchoolId = school.id
  }

  /// Validates a single form field (called on blur/submit)
  /// - Parameters:
  ///   - field: KeyPath to the field in CoachFormState
  ///   - value: The current field value
  func validateField(_ field: KeyPath<CoachFormState, String>, value: String) {
    logger.debug("Validating field: \(String(describing: field))")

    guard let (validator, setError) = fieldValidators[field] else {
      logger.warning("Unhandled field validation: \(String(describing: field))")
      return
    }

    let error = validator(value)
    setError(&formErrors, error)

    if let error {
      logger.debug("Field validation failed: \(error)")
    }
  }

  /// Validates the role field (called on picker change)
  /// - Parameter role: The selected role (optional)
  func validateRole(_ role: CoachRole?) {
    logger.debug("Validating role: \(role?.rawValue ?? "nil")")
    formErrors.role = FieldValidator.validateRole(role?.rawValue)
  }

  /// Submits the coach form after full validation
  /// - Returns: The newly created Coach on success, nil on failure
  func submitCoach() async -> Coach? {
    guard await !writeGate.blocksWrite() else { return nil }
    logger.debug("Submitting coach form")

    // 1. Full validation
    formErrors = validateAllFields()

    guard !formErrors.hasErrors else {
      logger.warning("Form validation failed: \(self.formErrors.allErrors.count) errors")
      announceErrorsForAccessibility()
      refusedSaves += 1
      return nil
    }

    guard let schoolId = formState.selectedSchoolId else {
      logger.error("No school selected")
      submitError = "Please select a school"
      return nil
    }

    // 2. Prepare data with sanitization
    var request: CoachCreateRequest
    do {
      guard let prepared = try CoachCreateRequest.from(
        form: formState,
        schoolId: schoolId,
        userId: userId,
        familyUnitId: familyUnitId
      ) else {
        submitError = "Failed to prepare coach data. Please check all required fields."
        return nil
      }
      request = prepared
    } catch {
      logger.error("Refusing to create coach: \(error.localizedDescription)")
      submitError = error.localizedDescription
      return nil
    }

    request.id = retryID
    logger.debug("Prepared request: \(request.firstName) \(request.lastName) (\(request.role))")

    // 3. Submit to API
    isSubmitting = true
    submitError = nil
    defer { isSubmitting = false }

    do {
      let newCoach = try await coachesService.createCoach(request: request)
      retryID = CoachCreateRequest.newID()
      logger.info("Coach created successfully: \(newCoach.id)")

      // Invalidate CoachesListViewModel's cached list (Phase 3.6) so the new
      // coach appears immediately on next visit instead of waiting out the TTL.
      await InMemoryCache.shared.remove(forKey: ListCacheKeys.coaches(familyUnitId: request.familyUnitId))

      // Success announcement with haptic feedback
      let announcement = "Coach \(newCoach.firstName) \(newCoach.lastName) added successfully"
      announcer.announce(announcement)

      return newCoach

    } catch {
      logger.error("Failed to create coach: \(error.localizedDescription)")
      let message = await writeGate.explanation(for: error) ?? "Failed to create coach. Please try again."
      submitError = message

      // Error announcement with haptic feedback
      announcer.announce(message)

      return nil
    }
  }

  // MARK: - Private Helpers

  /// Validates all form fields at once
  /// - Returns: CoachFormErrors with all validation errors
  private func validateAllFields() -> CoachFormErrors {
    CoachFormErrors(
      role: FieldValidator.validateRole(formState.role?.rawValue),
      firstName: FieldValidator.validateFirstName(formState.firstName),
      lastName: FieldValidator.validateLastName(formState.lastName),
      email: FieldValidator.validateEmail(formState.email),
      phone: FieldValidator.validatePhone(formState.phone),
      twitterHandle: FieldValidator.validateTwitterHandle(formState.twitterHandle),
      instagramHandle: FieldValidator.validateInstagramHandle(formState.instagramHandle),
      notes: FieldValidator.validateNotes(formState.notes)
    )
  }

  /// A refused field is cleared as soon as it is right, so Add comes back without leaving the field. Nothing is
  /// ever added here: new errors wait for the field to be left, or for a save.
  private func clearCorrectedErrors() {
    guard formErrors.hasErrors else { return }
    let current = validateAllFields()
    if current.firstName == nil { formErrors.firstName = nil }
    if current.lastName == nil { formErrors.lastName = nil }
    if current.email == nil { formErrors.email = nil }
    if current.phone == nil { formErrors.phone = nil }
    if current.twitterHandle == nil { formErrors.twitterHandle = nil }
    if current.instagramHandle == nil { formErrors.instagramHandle = nil }
    if current.notes == nil { formErrors.notes = nil }
  }

  /// Announces form errors for VoiceOver users
  private func announceErrorsForAccessibility() {
    let errorCount = formErrors.allErrors.count
    let errorList = formErrors.allErrors.joined(separator: ", ")
    let announcement = "Form has \(errorCount) error\(errorCount == 1 ? "" : "s"): \(errorList)"

    logger.debug("Announcing errors: \(announcement)")
    announcer.announce(announcement)
  }

  // MARK: - Public Helpers

  /// Clears all form errors
  func clearErrors() {
    logger.debug("Clearing all form errors")
    formErrors = CoachFormErrors.empty
    submitError = nil
  }

  /// Resets the entire form to initial state
  func resetForm() {
    logger.debug("Resetting form to initial state")
    formState = CoachFormState()
    formErrors = CoachFormErrors.empty
    submitError = nil
  }

}
