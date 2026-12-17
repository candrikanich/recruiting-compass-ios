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
            TextField("School Name", text: $schoolName)
              .accessibilityLabel(String(localized: "School name, not listed"))
              .multilineTextAlignment(.trailing)
          }
        } header: {
          Text("Enter the school name")
        }
      }
      .navigationTitle("School Not Listed")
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
