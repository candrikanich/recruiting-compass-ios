import SwiftUI

struct OtherSchoolSheet: View {
  @Binding var schoolName: String
  let onContinue: () -> Void
  let onCancel: () -> Void

  var body: some View {
    NavigationStack {
      Form {
        Section {
          LabeledContent("School name") {
            TextField("School name", text: $schoolName, prompt: Text(""))
              .accessibilityLabel(String(localized: "School name, not listed"))
              .multilineTextAlignment(.trailing)
          }
        } header: {
          Text("Enter the school name")
        }
      }
      .navigationTitle("School not listed")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel", action: onCancel)
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Continue", action: onContinue)
            .disabled(schoolName.trimmingCharacters(in: .whitespaces).isEmpty)
        }
      }
    }
    .presentationDetents([.medium])
    .accessibilityIdentifier("other-school-modal")
  }
}
