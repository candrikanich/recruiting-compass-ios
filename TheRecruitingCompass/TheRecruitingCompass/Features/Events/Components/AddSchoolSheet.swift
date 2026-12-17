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
            TextField("School Name", text: $schoolName)
              .accessibilityLabel(String(localized: "School name, required"))
              .accessibilityIdentifier("new-school-name-field")
              .multilineTextAlignment(.trailing)
          }
          LabeledContent("Location (optional)") {
            TextField("Location (optional)", text: $schoolLocation)
              .accessibilityLabel(String(localized: "School location, optional"))
              .accessibilityIdentifier("new-school-location-field")
              .multilineTextAlignment(.trailing)
          }
        } header: {
          Text("School Details")
        }
      }
      .navigationTitle("Add New School")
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
            Button("Save School", action: onSave)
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
