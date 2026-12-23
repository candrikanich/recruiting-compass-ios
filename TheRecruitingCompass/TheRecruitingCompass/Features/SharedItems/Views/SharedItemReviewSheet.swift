import SwiftUI

/// Reviews one shared item: picks the athlete when there is a choice, then shows the usual form with the item filled in.
struct SharedItemReviewSheet: View {
  let viewModel: SharedItemReviewViewModel
  @Environment(EntitlementStore.self) private var appPlan: EntitlementStore?
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    content
      .environment(viewModel.otherFamilyPlan ?? appPlan)
      .task { await viewModel.start() }
  }

  @ViewBuilder
  private var content: some View {
    switch viewModel.step {
    case .video(let editor, let draft):
      NavigationStack {
        AddEditVideoLinkView(
          viewModel: editor, editingLink: nil, draft: draft, athleteName: viewModel.athleteName,
          onSaved: viewModel.saved
        )
        .errorAlert(Bindable(editor).errorMessage)
        .writeGated(by: editor.writeGate, closesScreen: true)
      }
      .interactiveDismissDisabled(editor.isSubmitting)
    case .document(let documents):
      DocumentUploadSheet(viewModel: documents, athleteName: viewModel.athleteName)
        .writeGated(by: documents.writeGate, closesScreen: true)
        .interactiveDismissDisabled(documents.isUploading)
        .onChange(of: documents.isUploadFormPresented) { _, isPresented in
          if !isPresented { dismiss() }
        }
    case .event(let form):
      NavigationStack {
        CreateEventView(viewModel: form, athleteName: viewModel.athleteName) { _ in
          viewModel.saved()
          dismiss()
        }
      }
      .interactiveDismissDisabled(form.isSaving || form.hasUnsavedChanges)
    default:
      NavigationStack {
        beforeForm
          .navigationTitle("Review shared item")
          .navigationBarTitleDisplayMode(.inline)
          .toolbar {
            ToolbarItem(placement: .cancellationAction) {
              Button("Cancel") { dismiss() }
            }
          }
      }
    }
  }

  @ViewBuilder
  private var beforeForm: some View {
    switch viewModel.step {
    case .loading, .video, .document, .event:
      ProgressView("Loading")
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    case .chooseAthlete(let athletes):
      athleteList(athletes)
    case .failed:
      ContentUnavailableView {
        Label("Couldn't open this", systemImage: "wifi.exclamationmark")
      } description: {
        Text("Check your connection and try again. It's still in your shared items.")
      } actions: {
        Button("Try again") { Task { await viewModel.start() } }
          .buttonStyle(.borderedProminent)
      }
    case .noAthlete:
      ContentUnavailableView(
        "No athlete in your family yet", systemImage: "person.crop.circle.badge.questionmark",
        description: Text("Once your athlete joins, you can save this for them. It's still in your shared items."))
    case .readOnlyPlan(let athleteName):
      ContentUnavailableView(
        "Read-only plan", systemImage: "lock",
        description: Text("\(athleteName)'s family is on a read-only plan. Switch to that family on Home to see its plan."))
    case .videoLinksFull(let limit):
      ContentUnavailableView(
        "Video links are full", systemImage: "play.rectangle",
        description: Text("A profile holds up to \(limit) video links. Delete one, then review this again."))
    case .fileMissing:
      ContentUnavailableView(
        "This file is gone", systemImage: "doc.questionmark",
        description: Text("Discard this item, then share the file again."))
    }
  }

  private func athleteList(_ athletes: [AthleteRecipient]) -> some View {
    List {
      Section {
        ForEach(athletes) { athlete in
          Button {
            Task { await viewModel.choose(athlete) }
          } label: {
            VStack(alignment: .leading, spacing: 2) {
              Text(athlete.name)
                .foregroundStyle(.primary)
              if let family = athlete.familyLabel {
                Text(family)
                  .font(.brand(.caption))
                  .foregroundStyle(.secondary)
              }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
          }
          .buttonStyle(.plain)
        }
      } header: {
        Text("Who is this for?")
      } footer: {
        Text(viewModel.item.title)
      }
    }
  }
}
