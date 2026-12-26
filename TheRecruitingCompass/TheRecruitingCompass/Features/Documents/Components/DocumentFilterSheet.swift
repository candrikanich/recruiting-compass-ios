import SwiftUI

struct DocumentFilterSheet: View {
  @Bindable var viewModel: DocumentsListViewModel

  var body: some View {
    NavigationStack {
      Form {
        Section("Type") {
          ForEach(DocumentType.allCases, id: \.self) { type in
            Button {
              viewModel.toggleType(type)
            } label: {
              HStack {
                Label(type.label, systemImage: type.systemImage)
                Spacer()
                if viewModel.selectedTypes.contains(type) {
                  Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Color.accentPrimary)
                }
              }
            }
            .accessibilityLabel(String(localized: "\(type.label) filter"))
            .accessibilityAddTraits(viewModel.selectedTypes.contains(type) ? .isSelected : [])
          }
        }

        Section("School") {
          Picker("School", selection: $viewModel.selectedSchoolId) {
            Text("All schools").tag(nil as String?)
            Text("General (no school)").tag("general" as String?)
            ForEach(viewModel.schools, id: \.id) { school in
              Text(school.name).tag(school.id as String?)
            }
          }
          .accessibilityLabel(String(localized: "Filter by school"))
        }

        Section("Status") {
          Toggle("Shared only", isOn: $viewModel.showSharedOnly)
            .accessibilityLabel(String(localized: "Show only shared documents"))
        }
      }
      .navigationTitle("Filter documents")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Close") {
            viewModel.isFilterSheetPresented = false
          }
        }
        ToolbarItem(placement: .confirmationAction) {
          if viewModel.hasActiveFilters {
            Button("Clear") {
              viewModel.clearFilters()
            }
          }
        }
      }
    }
  }
}
