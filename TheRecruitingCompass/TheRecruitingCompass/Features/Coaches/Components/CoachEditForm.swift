import SwiftUI

struct CoachEditForm: View {
  @Binding var editedCoach: EditableCoach
  let validationErrors: [String: String]
  let isSaving: Bool
  let onSave: () async -> Void
  let onCancel: () -> Void

  @Environment(\.sizeCategory) private var sizeCategory

  @State private var isNextContactEnabled: Bool = false
  @State private var nextContactDateTemp: Date = .now

  private var minFieldHeight: CGFloat {
    sizeCategory.isAccessibilityCategory ? 50 : 44
  }

  var body: some View {
    NavigationStack {
      Form {
        Section("Basic information") {
          LabeledContent("First name") {
            TextField("First name", text: $editedCoach.firstName, prompt: Text(""))
              .textInputAutocapitalization(.words)
              .autocorrectionDisabled()
              .frame(minHeight: minFieldHeight)
              .accessibilityLabel(String(localized: "First Name"))
              .multilineTextAlignment(.trailing)
          }

          if let error = validationErrors["firstName"] {
            Text(error)
              .font(.brand(.caption))
              .foregroundStyle(Color.errorRed)
              .accessibilityLabel(String(localized: "First name error: \(error)"))
          }

          LabeledContent("Last name") {
            TextField("Last name", text: $editedCoach.lastName, prompt: Text(""))
              .textInputAutocapitalization(.words)
              .autocorrectionDisabled()
              .frame(minHeight: minFieldHeight)
              .accessibilityLabel(String(localized: "Last Name"))
              .multilineTextAlignment(.trailing)
          }

          if let error = validationErrors["lastName"] {
            Text(error)
              .font(.brand(.caption))
              .foregroundStyle(Color.errorRed)
              .accessibilityLabel(String(localized: "Last name error: \(error)"))
          }

          Picker("Role", selection: $editedCoach.position) {
            Text("Head coach").tag("head")
            Text("Assistant coach").tag("assistant")
            Text("Recruiting coordinator").tag("recruiting")
          }
          .frame(minHeight: minFieldHeight)
          .accessibilityLabel(String(localized: "Coach role"))
        }

        Section("Contact information") {
          LabeledContent("Email") {
            TextField("Email", text: $editedCoach.email, prompt: Text(""))
              .textInputAutocapitalization(.never)
              .keyboardType(.emailAddress)
              .autocorrectionDisabled()
              .frame(minHeight: minFieldHeight)
              .accessibilityLabel(String(localized: "Email address"))
              .multilineTextAlignment(.trailing)
          }

          if let error = validationErrors["email"] {
            Text(error)
              .font(.brand(.caption))
              .foregroundStyle(Color.errorRed)
              .accessibilityLabel(String(localized: "Email error: \(error)"))
          }

          LabeledContent("Phone") {
            TextField("Phone", text: $editedCoach.phone, prompt: Text(""))
              .keyboardType(.phonePad)
              .frame(minHeight: minFieldHeight)
              .accessibilityLabel(String(localized: "Phone number"))
              .multilineTextAlignment(.trailing)
          }

          if let error = validationErrors["phone"] {
            Text(error)
              .font(.brand(.caption))
              .foregroundStyle(Color.errorRed)
              .accessibilityLabel(String(localized: "Phone error: \(error)"))
          }
        }

        Section("Social media") {
          LabeledContent("Twitter handle") {
            TextField("Twitter handle", text: $editedCoach.twitterHandle, prompt: Text(""))
              .textInputAutocapitalization(.never)
              .autocorrectionDisabled()
              .frame(minHeight: minFieldHeight)
              .accessibilityLabel(String(localized: "Twitter handle"))
              .multilineTextAlignment(.trailing)
          }

          if let error = validationErrors["twitterHandle"] {
            Text(error)
              .font(.brand(.caption))
              .foregroundStyle(Color.errorRed)
              .accessibilityLabel(String(localized: "Twitter error: \(error)"))
          }

          LabeledContent("Instagram handle") {
            TextField("Instagram handle", text: $editedCoach.instagramHandle, prompt: Text(""))
              .textInputAutocapitalization(.never)
              .autocorrectionDisabled()
              .frame(minHeight: minFieldHeight)
              .accessibilityLabel(String(localized: "Instagram handle"))
              .multilineTextAlignment(.trailing)
          }

          if let error = validationErrors["instagramHandle"] {
            Text(error)
              .font(.brand(.caption))
              .foregroundStyle(Color.errorRed)
              .accessibilityLabel(String(localized: "Instagram error: \(error)"))
          }
        }

        Section("Details") {
          LabeledContent("Source") {
            TextField("Source", text: $editedCoach.source, prompt: Text(""))
              .frame(minHeight: minFieldHeight)
              .accessibilityLabel(String(localized: "Source"))
              .multilineTextAlignment(.trailing)
          }

          VStack(alignment: .leading, spacing: 8) {
            Text("Tags")
              .font(.brand(.caption))
              .foregroundStyle(.secondary)
            CoachTagsCard(
              tags: editedCoach.tags,
              onAdd: { editedCoach.tags = CoachTagsValidator.sanitize(editedCoach.tags + [$0]) },
              onRemove: { tag in editedCoach.tags.removeAll { $0 == tag } }
            )
          }
        }

        Section("Follow-up") {
          DatePicker(
            "Next contact",
            selection: $nextContactDateTemp,
            displayedComponents: .date
          )
          .frame(minHeight: minFieldHeight)
          .disabled(!isNextContactEnabled)
          .accessibilityLabel(String(localized: "Next contact date"))

          Toggle(
            isOn: $isNextContactEnabled
          ) {
            Text("Set next contact date")
          }
          .onChange(of: isNextContactEnabled) { _, newValue in
            if newValue {
              editedCoach.nextContactDate = nextContactDateTemp
            } else {
              editedCoach.nextContactDate = nil
            }
          }
          .accessibilityLabel(String(localized: "Toggle next contact date"))

          Stepper(
            "Follow-up in \(editedCoach.followUpThresholdDays) days",
            value: $editedCoach.followUpThresholdDays,
            in: 1...365
          )
          .accessibilityLabel(String(localized: "Follow-up threshold: \(editedCoach.followUpThresholdDays) days"))
        }
      }
      .navigationTitle("Edit coach")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel", action: onCancel)
            .disabled(isSaving)
        }

        ToolbarItem(placement: .confirmationAction) {
          if isSaving {
            ProgressView()
              .accessibilityLabel(String(localized: "Saving changes"))
          } else {
            Button("Save") {
              Task {
                await onSave()
              }
            }
            .disabled(isSaving)
            .accessibilityLabel(String(localized: "Save coach changes"))
          }
        }
      }
      .disabled(isSaving)
      .onAppear {
        isNextContactEnabled = editedCoach.nextContactDate != nil
        nextContactDateTemp = editedCoach.nextContactDate ?? .now
      }
    }
  }
}

#Preview {
  CoachEditForm(
    editedCoach: .constant(EditableCoach(
      from: Coach(
        id: "coach-1",
        firstName: "John",
        lastName: "Smith",
        email: "john@university.edu",
        phone: "555-0123",
        position: "head",
        schoolId: "school-1",
        twitterHandle: "@coachsmith",
        instagramHandle: "@coachsmith",
        notes: "Great recruiter",
        lastContactDate: "2026-01-15T10:00:00Z",
        createdAt: "2025-01-01T00:00:00Z",
        updatedAt: "2026-01-15T10:00:00Z"
      )
    )),
    validationErrors: [:],
    isSaving: false,
    onSave: {},
    onCancel: {}
  )
}

#Preview("With Validation Errors") {
  CoachEditForm(
    editedCoach: .constant(EditableCoach(
      from: Coach(
        id: "coach-1",
        firstName: "",
        lastName: "S",
        email: "invalid-email",
        phone: "555-0123",
        position: "head",
        schoolId: "school-1",
        twitterHandle: "@verylonghandlethatismorethan15chars",
        instagramHandle: "@coachsmith",
        notes: "Great recruiter",
        lastContactDate: "2026-01-15T10:00:00Z",
        createdAt: "2025-01-01T00:00:00Z",
        updatedAt: "2026-01-15T10:00:00Z"
      )
    )),
    validationErrors: [
      "firstName": "Name is required",
      "lastName": "Name must be at least 2 characters",
      "email": "Enter a valid email address",
      "twitterHandle": "Twitter handle must be 15 characters or less"
    ],
    isSaving: false,
    onSave: {},
    onCancel: {}
  )
}
