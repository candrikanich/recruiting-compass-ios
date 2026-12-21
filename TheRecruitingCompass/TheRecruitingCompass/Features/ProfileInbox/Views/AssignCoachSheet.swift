import SwiftUI

/// Assign a lead to a coach (web `AssignCoachModal.vue`): same fields, same order, same enable rule.
struct AssignCoachSheet: View {
  @State var viewModel: AssignCoachViewModel
  let onResolved: () -> Void
  @Environment(\.dismiss) private var dismiss
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    NavigationStack {
      Form {
        if viewModel.isLoading {
          Section { ProgressView().frame(maxWidth: .infinity) }
        } else {
          schoolSection
          if !viewModel.schoolId.isEmpty { coachSection }
          if let error = viewModel.submitError {
            Section {
              Text("Couldn't assign this lead").font(.brand(.headline)).foregroundStyle(Color.errorRed)
              Text(error).font(.brand(.subheadline)).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("assign-error")
          }
        }
      }
      .navigationTitle("Assign to a coach")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }.disabled(viewModel.isSubmitting)
        }
        ToolbarItem(placement: .confirmationAction) {
          Button(viewModel.isSubmitting ? String(localized: "Assigning…") : String(localized: "Assign")) {
            Task { await viewModel.confirm() }
          }
          .accessibilityLabel(String(localized: "Assign and log interaction"))
          .disabled(!viewModel.canConfirm)
          .accessibilityIdentifier("assign-confirm")
        }
      }
      .interactiveDismissDisabled(viewModel.isSubmitting)
      .task { await viewModel.load() }
      .onChange(of: viewModel.didResolve) { _, resolved in
        guard resolved else { return }
        onResolved()
        dismiss()
      }
    }
  }

  @ViewBuilder
  private var schoolSection: some View {
    Section("School") {
      stackedAtLargeSizes("School") {
        Picker("School", selection: $viewModel.schoolId) {
          Text("Select a school…").tag("")
          ForEach(viewModel.schools) { school in Text(school.name).tag(school.id) }
        }
        .accessibilityIdentifier("assign-school")
      }
    }
  }

  @ViewBuilder
  private var coachSection: some View {
    Section("Coach") {
      if !viewModel.coachesAtSchool.isEmpty {
        stackedAtLargeSizes("Existing coaches at this school") {
          Picker("Existing coaches at this school", selection: coachSelection) {
            Text("Select an existing coach…").tag("")
            ForEach(viewModel.coachesAtSchool) { coach in Text(coach.fullName).tag(coach.id) }
          }
          .accessibilityIdentifier("assign-existing-coach")
        }
      }
      Button("+ Create new coach") { viewModel.startCreatingCoach() }
        .frame(minHeight: 44, alignment: .leading)
        .accessibilityIdentifier("assign-create-coach")
    }
    if viewModel.isCreatingCoach {
      Section("New coach") {
        TextField("First name", text: $viewModel.firstName)
          .textContentType(.givenName)
          .accessibilityIdentifier("assign-first-name")
        TextField("Last name", text: $viewModel.lastName)
          .textContentType(.familyName)
          .accessibilityIdentifier("assign-last-name")
        TextField("Email", text: $viewModel.email)
          .textContentType(.emailAddress)
          .keyboardType(.emailAddress)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
          .accessibilityIdentifier("assign-email")
        Picker("Role", selection: $viewModel.role) {
          ForEach(CoachRole.allCases, id: \.self) { role in Text(role.displayName).tag(role) }
        }
      }
    }
  }

  /// At accessibility sizes a picker's label and value share one line and both truncate; stack them so each gets the width.
  @ViewBuilder
  private func stackedAtLargeSizes<Content: View>(_ label: LocalizedStringKey, @ViewBuilder _ content: () -> Content) -> some View {
    if dynamicTypeSize.isAccessibilitySize {
      VStack(alignment: .leading, spacing: 4) {
        Text(label).font(.brand(.subheadline)).foregroundStyle(.secondary)
        content().labelsHidden().frame(maxWidth: .infinity, alignment: .leading)
      }
    } else {
      content()
    }
  }

  private var coachSelection: Binding<String> {
    Binding(get: { viewModel.selectedCoachId }, set: { viewModel.selectExistingCoach($0) })
  }
}
