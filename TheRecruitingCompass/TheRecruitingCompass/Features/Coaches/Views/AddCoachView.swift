//
//  AddCoachView.swift
//  TheRecruitingCompass
//
//  Created on 2026-02-10
//  Phase 5: Main View - Two-step form flow for adding a coach
//

import SwiftUI

struct AddCoachView: View {
  @State private var viewModel: AddCoachViewModel
  @Environment(\.dismiss) private var dismiss
  @Environment(\.horizontalSizeClass) private var sizeClass
  @Binding var navigationPath: NavigationPath
  @State private var isAddingSchool = false
  private let familyUnitId: String?
  private let userId: String
  /// Where the form was opened from decides what follows a save; without this, the new coach's
  /// detail takes the form's place in the stack.
  private let onSaved: ((Coach) -> Void)?

  init(
    coachesService: CoachesManaging,
    familyUnitId: String?,
    userId: String,
    navigationPath: Binding<NavigationPath>,
    preselectedSchoolId: String? = nil,
    locksPreselectedSchool: Bool = true,
    onSaved: ((Coach) -> Void)? = nil
  ) {
    _viewModel = State(initialValue: AddCoachViewModel(
      coachesService: coachesService,
      familyUnitId: familyUnitId,
      userId: userId,
      preselectedSchoolId: preselectedSchoolId,
      locksPreselectedSchool: locksPreselectedSchool
    ))
    _navigationPath = navigationPath
    self.familyUnitId = familyUnitId
    self.userId = userId
    self.onSaved = onSaved
  }

  // MARK: - Computed Properties

  var body: some View {
    Form {
      schoolSelectionSection

      if viewModel.isFormVisible {
        coachFormSection
        actionsSection
      } else {
        infoPromptSection
      }
    }
    // iPad: constrain + center the Form rather than reflowing it into FormContainerView —
    // Form/Section provide grouped-row styling that a plain ScrollView/VStack would lose.
    .frame(maxWidth: sizeClass == .regular ? 672 : .infinity)
    .frame(maxWidth: .infinity)
    .navigationTitle("Add coach")
      .navigationBarTitleDisplayMode(.inline)
      .navigationBarBackButtonHidden(true)
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
        Button {
          dismiss()
        } label: {
          Label("Back", systemImage: "chevron.left")
        }
          // A save finishing after Back would replace or pop whatever screen is on top by then.
          .disabled(viewModel.isSubmitting)
          .accessibilityLabel(String(localized: "Back to coaches list"))
        }
      }
      .task {
        await viewModel.loadSchools()
      }
      .sheet(isPresented: $isAddingSchool) {
        NavigationStack {
          // Back to this form with the new school chosen, so the coach can be finished.
          AddSchoolView(
            schoolsService: SchoolsServiceImpl(supabaseManager: .shared),
            familyUnitId: familyUnitId,
            userId: userId,
            onSaved: { school in
              isAddingSchool = false
              Task { await viewModel.useNewSchool(school) }
            }
          )
        }
      }
      .writeGated(by: viewModel.writeGate, closesScreen: true)
      .alert("Error", isPresented: $viewModel.isShowingError) {
      } message: {
        if let error = viewModel.submitError {
          Text(error)
        }
      }
  }

  // MARK: - Sections

  @ViewBuilder
  private var schoolSelectionSection: some View {
    Section {
      if viewModel.isLoadingSchools {
        LoadingStateView(message: "Loading schools...")
      } else if viewModel.schools.isEmpty {
        EmptyStateView(
          icon: "building.2.fill",
          title: "No schools found",
          message: "You need to add a school before adding a coach",
          actionTitle: String(localized: "Add school")
        ) {
          isAddingSchool = true
        }
      } else {
        SchoolPicker(
          selectedSchoolId: $viewModel.formState.selectedSchoolId,
          schools: viewModel.schools,
          isDisabled: viewModel.isSubmitting || viewModel.isSchoolLocked
        )
        .onChange(of: viewModel.formState.selectedSchoolId) {
          announceSchoolSelection()
        }

        if viewModel.selectedSchool != nil {
          FindCoachesHint(link: viewModel.coachSource)
            .task(id: viewModel.formState.selectedSchoolId) { await viewModel.findMissingAthleticsSite() }
        }
      }
    }
  }

  @ViewBuilder
  private var coachFormSection: some View {
    Section {
      // Error summary banner
      if viewModel.formErrors.hasErrors {
        FormErrorSummary(
          errors: viewModel.formErrors.allErrors,
          onDismiss: {
            viewModel.clearErrors()
          }
        )
      }

      // All form fields
      CoachFormView(
        formState: $viewModel.formState,
        formErrors: $viewModel.formErrors,
        isDisabled: viewModel.isSubmitting,
        onValidateField: viewModel.validateField,
        onValidateRole: viewModel.validateRole,
        refusedSaves: viewModel.refusedSaves
      )
    }
  }

  @ViewBuilder
  private var actionsSection: some View {
    Section {
      submitButton
      cancelButton
    }
  }

  @ViewBuilder
  private var infoPromptSection: some View {
    Section {
      infoPrompt
    }
  }

  // MARK: - Info Prompt (Select School)

  @ViewBuilder
  private var infoPrompt: some View {
    HStack(spacing: 12) {
      Image(systemName: "info.circle.fill")
        .foregroundStyle(Color.accentPrimary)
        .accessibilityHidden(true)

      Text("Please select a school to continue")
        .font(.brand(.subheadline))
        .foregroundStyle(.secondary)
    }
    .padding(.vertical, 8)
    .accessibilityElement(children: .combine)
    .accessibilityLabel(String(localized: "Please select a school to continue adding a coach"))
  }

  // MARK: - Submit Button

  @ViewBuilder
  private var submitButton: some View {
    Button {
      Task {
        if let newCoach = await viewModel.submitCoach() {
          finishSaving(newCoach)
        }
      }
    } label: {
      HStack(spacing: 8) {
        if viewModel.isSubmitting {
          ProgressView()
            .progressViewStyle(.circular)
            .tint(.white)
        }
        Text(viewModel.submitButtonTitle)
          .fontWeight(.semibold)
      }
      .frame(maxWidth: .infinity, minHeight: 44)
    }
    .buttonStyle(.borderedProminent)
    .disabled(viewModel.isSubmitDisabled)
    .accessibilityLabel(viewModel.submitButtonTitle)
    .accessibilityHint(
      viewModel.isSubmitDisabled
        ? "Fill all required fields to enable"
        : "Create new coach"
    )
  }

  // MARK: - Cancel Button

  @ViewBuilder
  private var cancelButton: some View {
    Button("Cancel", role: .cancel) {
      dismiss()
    }
    .frame(minHeight: 44)
    .accessibilityLabel(String(localized: "Cancel adding coach"))
    .accessibilityHint("Return to coaches list without saving")
  }

  private func finishSaving(_ coach: Coach) {
    if let onSaved {
      onSaved(coach)
    } else {
      navigationPath.replaceAddForm(with: CoachDestination.detail(coach.id))
    }
  }

  // MARK: - Accessibility Announcements

  private func announceSchoolSelection() {
    guard let schoolId = viewModel.formState.selectedSchoolId,
          let school = viewModel.schools.first(where: { $0.id == schoolId }) else {
      return
    }

    let announcement = "School selected. \(school.name). Coach form now available."
    UIAccessibility.post(notification: .announcement, argument: announcement)
  }
}

// Preview requires service injection - see actual usage in CoachesListView navigation
