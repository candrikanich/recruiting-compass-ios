//
//  SchoolFormView.swift
//  TheRecruitingCompass
//
//  Created on 2026-02-11
//  Phase 6: View Components - School form fields with validation
//

import SwiftUI

struct SchoolFormView: View {
  @Binding var formState: SchoolFormState
  @Binding var formErrors: SchoolFormErrors
  let isDisabled: Bool
  let onValidateField: (KeyPath<SchoolFormState, String>, String) -> Void
  let onNcaaLookup: ((String) -> Void)? // Phase 1: Trigger NCAA lookup
  let onCharacterCountChange: ((Int) -> Void)? // Accessibility: Announce character count milestones
  /// Goes up each time a save is stopped by a field check.
  var refusedSaves = 0

  @FocusState private var focusedField: Field?
  @State private var isShowingMoreDetails = false
  @AccessibilityFocusState private var accessibilityField: Field?

  enum Field: Hashable {
    case name, location, city, state, conference, website, twitter, instagram, notes
  }

  var body: some View {
    VStack(spacing: 24) {
      SchoolFormNameField(
        formState: $formState,
        error: formErrors.name,
        isDisabled: isDisabled,
        focusedField: $focusedField,
        accessibilityField: $accessibilityField,
        onValidateField: onValidateField,
        onNcaaLookup: onNcaaLookup
      )

      SchoolFormLocationFields(
        formState: $formState,
        formErrors: formErrors,
        isDisabled: isDisabled,
        focusedField: $focusedField,
        accessibilityField: $accessibilityField,
        onValidateField: onValidateField
      )

      SchoolFormDivisionPicker(formState: $formState, error: formErrors.division, isDisabled: isDisabled)

      MoreDetailsToggle(
        isExpanded: $isShowingMoreDetails,
        filledIn: formState.filledInDetails,
        hasError: formErrors.firstFoldedField != nil
      )

      if isShowingMoreDetails {
        SchoolFormConferenceField(
          formState: $formState,
          error: formErrors.conference,
          isDisabled: isDisabled,
          focusedField: $focusedField,
          accessibilityField: $accessibilityField,
          onValidateField: onValidateField
        )

        SchoolFormWebsiteField(
          formState: $formState,
          error: formErrors.website,
          isDisabled: isDisabled,
          focusedField: $focusedField,
          accessibilityField: $accessibilityField,
          onValidateField: onValidateField
        )

        SchoolFormSocialMediaFields(
          formState: $formState,
          formErrors: formErrors,
          isDisabled: isDisabled,
          focusedField: $focusedField,
          accessibilityField: $accessibilityField,
          onValidateField: onValidateField
        )

        SchoolFormNotesField(
          formState: $formState,
          error: formErrors.notes,
          isDisabled: isDisabled,
          focusedField: $focusedField,
          accessibilityField: $accessibilityField,
          onValidateField: onValidateField,
          onCharacterCountChange: onCharacterCountChange
        )

        SchoolFormStatusPicker(formState: $formState, error: formErrors.status, isDisabled: isDisabled)
      }
    }
    // The Add button is disabled while there are errors, so one can only appear in a folded field when a
    // save was just refused.
    .onChange(of: formErrors.firstFoldedField) { _, field in
      guard let field, !isShowingMoreDetails else { return }
      isShowingMoreDetails = true
      MoreDetailsToggle.afterUnfolding { move(to: field) }
    }
    .onChange(of: refusedSaves) {
      guard let field = formErrors.firstField else { return }
      if formErrors.firstFoldedField != nil { isShowingMoreDetails = true }
      MoreDetailsToggle.afterUnfolding { move(to: field) }
    }
  }

  private func move(to field: Field) {
    focusedField = field
    accessibilityField = field
  }
}

extension SchoolFormErrors {
  /// The first problem in form order.
  var firstField: SchoolFormView.Field? {
    if name != nil { return .name }
    if city != nil { return .city }
    if state != nil { return .state }
    return firstFoldedField
  }

  /// The first problem in a field "More details" folds away, in form order.
  var firstFoldedField: SchoolFormView.Field? {
    if conference != nil { return .conference }
    if website != nil { return .website }
    if twitterHandle != nil { return .twitter }
    if instagramHandle != nil { return .instagram }
    if notes != nil { return .notes }
    return nil
  }
}

extension SchoolFormState {
  var hasContent: Bool {
    !(name.isEmpty && city.isEmpty && state.isEmpty && division == nil && filledInDetails.isEmpty)
  }

  /// Folded fields that already hold something, usually because college search filled them in.
  var filledInDetails: [String] {
    [
      (conference, String(localized: "conference")),
      (website, String(localized: "website")),
      (twitterHandle, String(localized: "Twitter handle")),
      (instagramHandle, String(localized: "Instagram handle")),
      (notes, String(localized: "notes"))
    ]
    .filter { !$0.0.isEmpty }
    .map(\.1)
  }
}

// MARK: - Name Field

private struct SchoolFormNameField: View {
  @Binding var formState: SchoolFormState
  let error: String?
  let isDisabled: Bool
  var focusedField: FocusState<SchoolFormView.Field?>.Binding
  var accessibilityField: AccessibilityFocusState<SchoolFormView.Field?>.Binding
  let onValidateField: (KeyPath<SchoolFormState, String>, String) -> Void
  let onNcaaLookup: ((String) -> Void)?

  var body: some View {
    FormFieldWrapper(label: "School name", isRequired: true, error: error) {
      TextField("e.g., Harvard University", text: $formState.name)
        .textFieldStyle(.roundedBorder)
        .textContentType(.organizationName)
        .autocapitalization(.words)
        .disabled(isDisabled)
        .focused(focusedField, equals: .name)
        .accessibilityFocused(accessibilityField, equals: .name)
        .onSubmit {
          onValidateField(\.name, formState.name)
          // Phase 1: Trigger NCAA lookup after validation
          onNcaaLookup?(formState.name)
        }
        .onChange(of: focusedField.wrappedValue) { oldValue, newValue in
          // Trigger NCAA lookup when name field loses focus
          if oldValue == .name && newValue != .name && !formState.name.isEmpty {
            onNcaaLookup?(formState.name)
          }
        }
        .accessibilityLabel(String(localized: "School name, required"))
        .accessibilityHint("Enter the school's full name")
    }
  }
}

// MARK: - Location Fields

private struct SchoolFormLocationFields: View {
  @Binding var formState: SchoolFormState
  let formErrors: SchoolFormErrors
  let isDisabled: Bool
  var focusedField: FocusState<SchoolFormView.Field?>.Binding
  var accessibilityField: AccessibilityFocusState<SchoolFormView.Field?>.Binding
  let onValidateField: (KeyPath<SchoolFormState, String>, String) -> Void

  var body: some View {
    AdaptiveHStackVStack {
      SchoolFormCityField(
        formState: $formState,
        error: formErrors.city,
        isDisabled: isDisabled,
        focusedField: focusedField,
        accessibilityField: accessibilityField,
        onValidateField: onValidateField
      )
      SchoolFormStateField(
        formState: $formState,
        error: formErrors.state,
        isDisabled: isDisabled,
        focusedField: focusedField,
        accessibilityField: accessibilityField,
        onValidateField: onValidateField
      )
    }
  }
}

private struct SchoolFormCityField: View {
  @Binding var formState: SchoolFormState
  let error: String?
  let isDisabled: Bool
  var focusedField: FocusState<SchoolFormView.Field?>.Binding
  var accessibilityField: AccessibilityFocusState<SchoolFormView.Field?>.Binding
  let onValidateField: (KeyPath<SchoolFormState, String>, String) -> Void

  var body: some View {
    FormFieldWrapper(label: "City", error: error) {
      TextField("e.g., Cambridge", text: $formState.city)
        .textFieldStyle(.roundedBorder)
        .textContentType(.addressCity)
        .autocapitalization(.words)
        .disabled(isDisabled)
        .focused(focusedField, equals: .city)
        .accessibilityFocused(accessibilityField, equals: .city)
        .onSubmit {
          onValidateField(\.city, formState.city)
        }
        .accessibilityLabel(String(localized: "City, optional"))
        .accessibilityHint("Enter the city where the school is located")
    }
  }
}

private struct SchoolFormStateField: View {
  @Binding var formState: SchoolFormState
  let error: String?
  let isDisabled: Bool
  var focusedField: FocusState<SchoolFormView.Field?>.Binding
  var accessibilityField: AccessibilityFocusState<SchoolFormView.Field?>.Binding
  let onValidateField: (KeyPath<SchoolFormState, String>, String) -> Void

  var body: some View {
    FormFieldWrapper(label: "State", error: error) {
      TextField("e.g., Massachusetts", text: $formState.state)
        .textFieldStyle(.roundedBorder)
        .textContentType(.addressState)
        .autocapitalization(.words)
        .disabled(isDisabled)
        .focused(focusedField, equals: .state)
        .accessibilityFocused(accessibilityField, equals: .state)
        .onSubmit {
          onValidateField(\.state, formState.state)
        }
        .accessibilityLabel(String(localized: "State, optional"))
        .accessibilityHint("Enter the state where the school is located")
    }
  }
}

// MARK: - Division Picker

private struct SchoolFormDivisionPicker: View {
  @Binding var formState: SchoolFormState
  let error: String?
  let isDisabled: Bool

  var body: some View {
    FormFieldWrapper(label: "Division", error: error) {
      Picker("Division", selection: $formState.division) {
        Text("Select division")
          .tag(nil as Division?)

        ForEach(Division.allCases, id: \.self) { division in
          Text(division.displayName)
            .tag(division as Division?)
        }
      }
      .pickerStyle(.menu)
      .disabled(isDisabled)
      // ✅ Accessibility: Hide visual label (FormFieldWrapper provides semantic label)
      .labelsHidden()
      .accessibilityHint("Select the school's NCAA division")
    }
  }
}

// MARK: - Conference Field

private struct SchoolFormConferenceField: View {
  @Binding var formState: SchoolFormState
  let error: String?
  let isDisabled: Bool
  var focusedField: FocusState<SchoolFormView.Field?>.Binding
  var accessibilityField: AccessibilityFocusState<SchoolFormView.Field?>.Binding
  let onValidateField: (KeyPath<SchoolFormState, String>, String) -> Void

  var body: some View {
    FormFieldWrapper(label: "Conference", error: error) {
      TextField("e.g., Ivy League", text: $formState.conference)
        .textFieldStyle(.roundedBorder)
        .autocapitalization(.words)
        .disabled(isDisabled)
        .focused(focusedField, equals: .conference)
        .accessibilityFocused(accessibilityField, equals: .conference)
        .onSubmit {
          onValidateField(\.conference, formState.conference)
        }
        .accessibilityLabel(String(localized: "Conference, optional"))
        .accessibilityHint("Enter the athletic conference name")
    }
  }
}

// MARK: - Website Field

private struct SchoolFormWebsiteField: View {
  @Binding var formState: SchoolFormState
  let error: String?
  let isDisabled: Bool
  var focusedField: FocusState<SchoolFormView.Field?>.Binding
  var accessibilityField: AccessibilityFocusState<SchoolFormView.Field?>.Binding
  let onValidateField: (KeyPath<SchoolFormState, String>, String) -> Void

  var body: some View {
    FormFieldWrapper(label: "Website", error: error) {
      TextField("https://example.edu", text: $formState.website)
        .textFieldStyle(.roundedBorder)
        .keyboardType(.URL)
        .textContentType(.URL)
        .autocapitalization(.none)
        .disabled(isDisabled)
        .focused(focusedField, equals: .website)
        .accessibilityFocused(accessibilityField, equals: .website)
        .onSubmit {
          onValidateField(\.website, formState.website)
        }
        .accessibilityLabel(String(localized: "Website, optional"))
        .accessibilityHint("Enter the school's website URL")
    }
  }
}

// MARK: - Social Media

private struct SchoolFormSocialMediaFields: View {
  @Binding var formState: SchoolFormState
  let formErrors: SchoolFormErrors
  let isDisabled: Bool
  var focusedField: FocusState<SchoolFormView.Field?>.Binding
  var accessibilityField: AccessibilityFocusState<SchoolFormView.Field?>.Binding
  let onValidateField: (KeyPath<SchoolFormState, String>, String) -> Void

  var body: some View {
    AdaptiveHStackVStack {
      SchoolFormTwitterField(
        formState: $formState,
        error: formErrors.twitterHandle,
        isDisabled: isDisabled,
        focusedField: focusedField,
        accessibilityField: accessibilityField,
        onValidateField: onValidateField
      )
      SchoolFormInstagramField(
        formState: $formState,
        error: formErrors.instagramHandle,
        isDisabled: isDisabled,
        focusedField: focusedField,
        accessibilityField: accessibilityField,
        onValidateField: onValidateField
      )
    }
  }
}

private struct SchoolFormTwitterField: View {
  @Binding var formState: SchoolFormState
  let error: String?
  let isDisabled: Bool
  var focusedField: FocusState<SchoolFormView.Field?>.Binding
  var accessibilityField: AccessibilityFocusState<SchoolFormView.Field?>.Binding
  let onValidateField: (KeyPath<SchoolFormState, String>, String) -> Void

  var body: some View {
    FormFieldWrapper(label: "Twitter handle", error: error) {
      TextField("@handle", text: $formState.twitterHandle)
        .textFieldStyle(.roundedBorder)
        .autocapitalization(.none)
        .disabled(isDisabled)
        .focused(focusedField, equals: .twitter)
        .accessibilityFocused(accessibilityField, equals: .twitter)
        .onSubmit {
          onValidateField(\.twitterHandle, formState.twitterHandle)
        }
        .accessibilityLabel(String(localized: "Twitter handle, optional"))
        .accessibilityHint("Enter the school's Twitter handle")
    }
  }
}

private struct SchoolFormInstagramField: View {
  @Binding var formState: SchoolFormState
  let error: String?
  let isDisabled: Bool
  var focusedField: FocusState<SchoolFormView.Field?>.Binding
  var accessibilityField: AccessibilityFocusState<SchoolFormView.Field?>.Binding
  let onValidateField: (KeyPath<SchoolFormState, String>, String) -> Void

  var body: some View {
    FormFieldWrapper(label: "Instagram handle", error: error) {
      TextField("@handle", text: $formState.instagramHandle)
        .textFieldStyle(.roundedBorder)
        .autocapitalization(.none)
        .disabled(isDisabled)
        .focused(focusedField, equals: .instagram)
        .accessibilityFocused(accessibilityField, equals: .instagram)
        .onSubmit {
          onValidateField(\.instagramHandle, formState.instagramHandle)
        }
        .accessibilityLabel(String(localized: "Instagram handle, optional"))
        .accessibilityHint("Enter the school's Instagram handle")
    }
  }
}

// MARK: - Notes

private struct SchoolFormNotesField: View {
  @Binding var formState: SchoolFormState
  let error: String?
  let isDisabled: Bool
  var focusedField: FocusState<SchoolFormView.Field?>.Binding
  var accessibilityField: AccessibilityFocusState<SchoolFormView.Field?>.Binding
  let onValidateField: (KeyPath<SchoolFormState, String>, String) -> Void
  let onCharacterCountChange: ((Int) -> Void)?

  var body: some View {
    FormFieldWrapper(label: "Notes", error: error) {
      VStack(spacing: 4) {
        ZStack(alignment: .topLeading) {
          if formState.notes.isEmpty {
            Text("Any notes about this school...")
              .foregroundStyle(.secondary)
              .padding(.horizontal, 4)
              .padding(.vertical, 8)
          }

          TextEditor(text: $formState.notes)
            .frame(minHeight: 100)
            .disabled(isDisabled)
            .focused(focusedField, equals: .notes)
            .accessibilityFocused(accessibilityField, equals: .notes)
            .onChange(of: formState.notes) { _, newValue in
              // Accessibility: Announce character count milestones
              onCharacterCountChange?(newValue.count)
            }
            .onChange(of: focusedField.wrappedValue) { _, newFocus in
              if newFocus != .notes && !formState.notes.isEmpty {
                onValidateField(\.notes, formState.notes)
              }
            }
        }
        .overlay(
          RoundedRectangle(cornerRadius: 6)
            .stroke(Color.Surface.borderStrong, lineWidth: 1)
        )
        .accessibilityLabel(String(localized: "Notes, optional"))
        .accessibilityHint("Enter any notes about this school")

        // Character count
        HStack {
          Spacer()
          Text("\(formState.notes.count) / \(SchoolFormState.notesCharacterLimit)")
            .font(.brand(.caption))
            .foregroundStyle(formState.notes.count > SchoolFormState.notesCharacterLimit ? Color.errorRed : .secondary)
            .accessibilityLabel(String(localized: "\(formState.notes.count) characters entered, limit \(SchoolFormState.notesCharacterLimit)"))
        }
      }
    }
  }
}

// MARK: - Status Picker

private struct SchoolFormStatusPicker: View {
  @Binding var formState: SchoolFormState
  let error: String?
  let isDisabled: Bool

  var body: some View {
    FormFieldWrapper(label: "Status", error: error) {
      Picker("Status", selection: $formState.status) {
        ForEach(SchoolStatus.selectable, id: \.self) { status in
          Text(status.displayName)
            .tag(status)
        }
      }
      .pickerStyle(.menu)
      .disabled(isDisabled)
      // ✅ Accessibility: Hide visual label (FormFieldWrapper provides semantic label)
      .labelsHidden()
      .accessibilityHint("Select the recruiting status for this school")
    }
  }
}

#Preview {
  @Previewable @State var formState = SchoolFormState()
  @Previewable @State var formErrors = SchoolFormErrors.empty

  ScrollView {
    SchoolFormView(
      formState: $formState,
      formErrors: $formErrors,
      isDisabled: false,
      onValidateField: { _, _ in },
      onNcaaLookup: { _ in },
      onCharacterCountChange: { _ in }
    )
    .padding()
  }
}
