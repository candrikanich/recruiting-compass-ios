import SwiftUI

struct AddEditVideoLinkView: View {
  private let viewModel: VideoLinksEditorViewModel
  private let editingLink: VideoLink?

  @State private var platform: VideoLinkPlatform
  @State private var url: String
  @State private var title: String
  @Environment(\.dismiss) private var dismiss

  init(viewModel: VideoLinksEditorViewModel, editingLink: VideoLink?) {
    self.viewModel = viewModel
    self.editingLink = editingLink
    _platform = State(initialValue: editingLink?.platform ?? .hudl)
    _url = State(initialValue: editingLink?.url ?? "")
    _title = State(initialValue: editingLink?.title ?? "")
  }

  private var feedback: VideoLinkURLFeedback { VideoLinkURLFeedback(input: url) }

  var body: some View {
    Form {
      Section {
        Picker("Platform", selection: $platform) {
          ForEach(VideoLinkPlatform.selectable, id: \.self) { platform in
            Text(platform.displayName).tag(platform)
          }
        }
        .accessibilityLabel(String(localized: "Platform picker"))

        LabeledContent("URL") {
          TextField("URL", text: $url, prompt: Text(""))
            .keyboardType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .accessibilityLabel(String(localized: "Video URL field"))
            .accessibilityHint("Required. Paste the link to your film")
            .multilineTextAlignment(.trailing)
        }

        if feedback.showsMessage {
          Text(verbatim: HTTPURL.invalidMessage)
            .font(.brand(.caption))
            .foregroundStyle(Color.errorRed)
        }

        LabeledContent("Title (optional)") {
          TextField("Title (optional)", text: $title, prompt: Text(""))
            .accessibilityLabel(String(localized: "Title field"))
            .accessibilityHint("Optional. A short label for this link")
            .multilineTextAlignment(.trailing)
        }
      }
    }
    .navigationTitle(editingLink == nil ? String(localized: "Add video link") : String(localized: "Edit video link"))
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .topBarLeading) {
        Button("Cancel") {
          dismiss()
        }
        .disabled(viewModel.isSubmitting)
      }
      ToolbarItem(placement: .topBarTrailing) {
        Button {
          Task {
            let success = await save()
            if success { dismiss() }
          }
        } label: {
          if viewModel.isSubmitting {
            ProgressView()
          } else {
            Text("Save")
          }
        }
        .disabled(!feedback.canSave || viewModel.isSubmitting)
      }
    }
  }

  private func save() async -> Bool {
    let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
    if let editingLink {
      return await viewModel.updateLink(
        id: editingLink.id, platform: platform, url: url,
        title: trimmedTitle.isEmpty ? nil : trimmedTitle)
    } else {
      return await viewModel.addLink(
        platform: platform, url: url,
        title: trimmedTitle.isEmpty ? nil : trimmedTitle)
    }
  }
}
