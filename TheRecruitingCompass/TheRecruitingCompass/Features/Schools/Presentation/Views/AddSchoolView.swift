//
//  AddSchoolView.swift
//  TheRecruitingCompass
//
//  Created on 2026-02-11
//  Phase 6: Main View - Form flow for adding a school
//

import SwiftUI

struct AddSchoolView: View {
  @State private var viewModel: AddSchoolViewModel
  @Environment(\.dismiss) private var dismiss
  @Environment(\.horizontalSizeClass) private var sizeClass
  @Binding var navigationPath: NavigationPath
  /// Where the form was opened from decides what follows a save; without this, the new school's
  /// detail takes the form's place in the stack.
  private let onSaved: ((School) -> Void)?

  init(
    schoolsService: SchoolsManaging,
    familyUnitId: String?,
    userId: String,
    navigationPath: Binding<NavigationPath>,
    onSaved: ((School) -> Void)? = nil
  ) {
    _viewModel = State(initialValue: SchoolsFactory.makeAddViewModel(
      schoolsService: schoolsService,
      familyUnitId: familyUnitId,
      userId: userId
    ))
    _navigationPath = navigationPath
    self.onSaved = onSaved
  }

  // MARK: - Computed Properties

  var body: some View {
    Form {
      AddSchoolAutocompleteToggleSection(
        formState: $viewModel.formState,
        searchQuery: $viewModel.searchQuery,
        selectedCollege: viewModel.selectedCollege,
        scorecardData: viewModel.scorecardData,
        isEnrichmentLoading: viewModel.isEnrichmentLoading,
        isSearching: viewModel.isSearching,
        searchResults: viewModel.searchResults,
        searchError: viewModel.searchError,
        onSearchQueryChanged: { viewModel.handleSearchQueryChanged($0) },
        onSelectCollege: { college in
          Task { await viewModel.selectCollege(college) }
        },
        onClearSelection: { viewModel.clearSelection() }
      )
      AddSchoolFormSection(
        formState: $viewModel.formState,
        formErrors: $viewModel.formErrors,
        isSubmitting: viewModel.isSubmitting,
        onValidateField: viewModel.validateField,
        onCharacterCountChange: viewModel.announceCharacterCountIfNeeded,
        onClearErrors: { viewModel.clearErrors() },
        onNameChanged: { viewModel.handleNameChanged($0) }
      )
      AddSchoolActionsSection(
        isSubmitting: viewModel.isSubmitting,
        isSubmitDisabled: viewModel.isSubmitDisabled,
        submitButtonTitle: viewModel.submitButtonTitle,
        onSubmit: {
          Task {
            if let newSchool = await viewModel.submitSchool() {
              finishSaving(newSchool)
            }
          }
        },
        onCancel: { dismiss() }
      )
    }
    // iPad: constrain + center the Form rather than reflowing it into FormContainerView —
    // Form/Section provide grouped-row styling that a plain ScrollView/VStack would lose.
    .frame(maxWidth: sizeClass == .regular ? 672 : .infinity)
    .frame(maxWidth: .infinity)
    .navigationTitle("Add school")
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
        .accessibilityLabel(String(localized: "Back to schools list"))
      }
    }
    .writeGated(by: viewModel.writeGate, closesScreen: true)
    .alert("Error", isPresented: $viewModel.isShowingError) {
    } message: {
      if let error = viewModel.submitError {
        Text(error)
      }
    }
    .confirmationDialog(
      "Duplicate school detected",
      isPresented: $viewModel.showDuplicateDialog,
      titleVisibility: .visible
    ) {
      Button("Cancel", role: .cancel) {
        viewModel.cancelDuplicate()
      }

      if let existing = viewModel.duplicateResult?.duplicate {
        Button("View existing school") {
          viewModel.resetDuplicateState()
          finishSaving(existing)
        }
      }

      if viewModel.duplicateResult?.allowsCreatingAnyway == true {
        Button("Proceed anyway") {
          Task {
            if let newSchool = await viewModel.proceedDespiteDuplicate() {
              finishSaving(newSchool)
            }
          }
        }
      }
    } message: {
      if let result = viewModel.duplicateResult,
         let duplicate = result.duplicate,
         let matchType = result.matchType {
        // ✅ Accessibility: Plain text for proper VoiceOver announcement
        Text(buildDuplicateMessage(duplicate: duplicate, matchType: matchType))
      }
    }
  }

  // MARK: - Helper Methods

  private func finishSaving(_ school: School) {
    if let onSaved {
      onSaved(school)
    } else {
      navigationPath.replaceAddForm(with: SchoolDestination.detail(school.id))
    }
  }

  /// Builds an accessible message for the duplicate school dialog
  private func buildDuplicateMessage(duplicate: School, matchType: DuplicateMatchType) -> String {
    var message = String(localized: "A school already exists that matches your entry:\n\n")
    message += "\(duplicate.name)\n\n"
    message += String(localized: "Match Type: \(matchType.displayLabel)\n")

    if let location = duplicate.location {
      message += String(localized: "Location: \(location)")
    }

    if matchType == .name {
      message += String(localized: "\n\nThis school is already on your list, so it can't be added again.")
    }

    return message
  }
}

// MARK: - Private Subviews

private struct AddSchoolAutocompleteToggleSection: View {
  @Binding var formState: SchoolFormState
  @Binding var searchQuery: String
  let selectedCollege: CollegeSearchResult?
  let scorecardData: CollegeDataResult?
  let isEnrichmentLoading: Bool
  let isSearching: Bool
  let searchResults: [CollegeSearchResult]
  let searchError: String?
  let onSearchQueryChanged: (String) -> Void
  let onSelectCollege: (CollegeSearchResult) -> Void
  let onClearSelection: () -> Void

  var body: some View {
    Section {
      // Phase 2: Enable toggle (was disabled in MVP)
      Toggle("Search college database", isOn: $formState.isAutocompleteEnabled)
        .accessibilityLabel(String(localized: "Search college database"))
        .accessibilityHint("Enable to search and auto-fill from college database")
        .accessibilityAddTraits(.isButton)

      // Phase 2: Autocomplete search and selected college card
      if formState.isAutocompleteEnabled {
        if let selectedCollege {
          // Phase 3: Show selected college card with enrichment loading
          SelectedCollegeCard(
            college: selectedCollege,
            isEnrichmentLoading: isEnrichmentLoading,
            onClear: onClearSelection
          )

          // Phase 3: Show College Scorecard data if available
          if let scorecardData {
            CollegeScorecardDataDisplay(data: scorecardData)
          }
        } else {
          // Show search field
          VStack(spacing: 8) {
            TextField("Search for college...", text: $searchQuery)
              .textFieldStyle(.roundedBorder)
              .textContentType(.organizationName)
              .autocapitalization(.words)
              .accessibilityLabel(String(localized: "College search"))
              .accessibilityHint("Type at least 3 characters to search")
              .onChange(of: searchQuery) { _, newValue in
                onSearchQueryChanged(newValue)
              }

            // Show character count hint if user has started typing but hasn't reached minimum
            if !searchQuery.isEmpty && searchQuery.count < 3 {
              Text("\(3 - searchQuery.count) more character\(searchQuery.count == 2 ? "" : "s") needed")
                .font(.brand(.caption))
                .foregroundStyle(.secondary)
            }

            // Show autocomplete dropdown if there are results or loading/error
            if isSearching || !searchResults.isEmpty || searchError != nil {
              SchoolAutocompleteDropdown(
                results: searchResults,
                isLoading: isSearching,
                error: searchError,
                onSelect: onSelectCollege
              )
            }
          }
        }
      }
    } header: {
      Text("College information")
    } footer: {
      if formState.isAutocompleteEnabled {
        Text("Search by college name to auto-fill school information")
          .accessibilityLabel(String(localized: "Search by college name to auto-fill"))
      } else {
        Text("Enable database search to auto-fill school information")
          .accessibilityLabel(String(localized: "Enable database search to auto-fill"))
      }
    }
  }
}

private struct AddSchoolFormSection: View {
  @Binding var formState: SchoolFormState
  @Binding var formErrors: SchoolFormErrors
  let isSubmitting: Bool
  let onValidateField: (KeyPath<SchoolFormState, String>, String) -> Void
  let onCharacterCountChange: (Int) -> Void
  let onClearErrors: () -> Void
  let onNameChanged: (String) -> Void

  var body: some View {
    Section {
      // Error summary banner
      if formErrors.hasErrors {
        FormErrorSummary(
          errors: formErrors.allErrors,
          onDismiss: onClearErrors
        )
      }

      // All form fields
      SchoolFormView(
        formState: $formState,
        formErrors: $formErrors,
        isDisabled: isSubmitting,
        onValidateField: onValidateField,
        onNcaaLookup: nil, // NCAA lookup triggered via .onChange below
        onCharacterCountChange: onCharacterCountChange
      )
    }
    .onChange(of: formState.name) { _, newName in
      onNameChanged(newName)
    }
  }
}

private struct AddSchoolActionsSection: View {
  let isSubmitting: Bool
  let isSubmitDisabled: Bool
  let submitButtonTitle: String
  let onSubmit: () -> Void
  let onCancel: () -> Void

  var body: some View {
    Section {
      AddSchoolSubmitButton(
        isSubmitting: isSubmitting,
        isDisabled: isSubmitDisabled,
        title: submitButtonTitle,
        onTap: onSubmit
      )
      AddSchoolCancelButton(onTap: onCancel)
    }
  }
}

private struct AddSchoolSubmitButton: View {
  let isSubmitting: Bool
  let isDisabled: Bool
  let title: String
  let onTap: () -> Void

  var body: some View {
    Button {
      onTap()
    } label: {
      HStack(spacing: 8) {
        if isSubmitting {
          ProgressView()
            .progressViewStyle(.circular)
            .tint(.white)
        }
        Text(title)
          .fontWeight(.semibold)
      }
      .frame(maxWidth: .infinity, minHeight: 44)
    }
    .buttonStyle(.borderedProminent)
    .disabled(isDisabled)
    .accessibilityLabel(title)
    .accessibilityHint(
      isDisabled
        ? "Fill all required fields to enable"
        : "Create new school"
    )
  }
}

private struct AddSchoolCancelButton: View {
  let onTap: () -> Void

  var body: some View {
    Button("Cancel", role: .cancel) {
      onTap()
    }
    .frame(minHeight: 44)
    .accessibilityLabel(String(localized: "Cancel adding school"))
    .accessibilityHint("Return to schools list without saving")
  }
}

#Preview {
  @Previewable @State var navigationPath = NavigationPath()

  NavigationStack(path: $navigationPath) {
    AddSchoolView(
      schoolsService: SchoolsFactory.makeRepository(),
      familyUnitId: "preview-family",
      userId: "preview-user",
      navigationPath: $navigationPath
    )
  }
}
