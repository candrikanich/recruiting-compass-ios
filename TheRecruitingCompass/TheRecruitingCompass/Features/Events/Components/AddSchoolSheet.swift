import SwiftUI

struct AddSchoolSheet: View {
  @Binding var schoolName: String
  @Binding var schoolLocation: String
  let isSaving: Bool
  let onSave: () -> Void
  let onCancel: () -> Void

  private var isSaveDisabled: Bool {
    isSaving || schoolName.trimmingCharacters(in: .whitespaces).isEmpty
  }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          LabeledContent("School name") {
            TextField("School name", text: $schoolName, prompt: Text(""))
              .accessibilityLabel(String(localized: "School name, required"))
              .accessibilityIdentifier("new-school-name-field")
              .multilineTextAlignment(.trailing)
          }
          LabeledContent("Location (optional)") {
            TextField("Location (optional)", text: $schoolLocation, prompt: Text(""))
              .accessibilityLabel(String(localized: "School location, optional"))
              .accessibilityIdentifier("new-school-location-field")
              .multilineTextAlignment(.trailing)
          }
        } header: {
          Text("School details")
        }
      }
      .navigationTitle("Add new school")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel", action: onCancel)
            .disabled(isSaving)
        }
        ToolbarItem(placement: .confirmationAction) {
          if isSaving {
            ProgressView()
              .accessibilityLabel(String(localized: "Saving school"))
          } else {
            Button("Save school", action: onSave)
              .disabled(isSaveDisabled)
              .accessibilityIdentifier("save-school-button")
          }
        }
      }
    }
    .presentationDetents([.medium])
    .interactiveDismissDisabled(isSaving)
    .accessibilityIdentifier("add-school-modal")
  }
}
