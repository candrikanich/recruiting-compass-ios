import SwiftUI

/// Asks for a name and an optional description, then saves the list's current search.
struct SaveSearchSheet: View {
  let viewModel: SavedSearchesViewModel
  let query: String
  let filters: SavedSearchFilters

  @Environment(\.dismiss) private var dismiss
  @State private var name = ""
  @State private var details = ""
  @State private var isSaving = false

  var body: some View {
    NavigationStack {
      Form {
        Section {
          LabeledContent("Name") {
            TextField("Name", text: $name, prompt: Text(""))
              .accessibilityIdentifier("saveSearchName")
              .multilineTextAlignment(.trailing)
          }
          TextField("Description (optional)", text: $details, axis: .vertical)
            .accessibilityIdentifier("saveSearchDescription")
        }
        if let error = viewModel.saveError {
          Section {
            Text(error)
              .foregroundStyle(Color.errorRed)
              .accessibilityIdentifier("saveSearchError")
          }
        }
      }
      .navigationTitle("Save this search")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Save") { Task { await save() } }
            .disabled(isSaving)
            .accessibilityIdentifier("saveSearchConfirm")
        }
      }
      .onAppear { viewModel.clearSaveError() }
    }
    .presentationDetents([.medium, .large])
  }

  private func save() async {
    isSaving = true
    defer { isSaving = false }
    if await viewModel.save(name: name, description: details, query: query, filters: filters) {
      dismiss()
    }
  }
}
