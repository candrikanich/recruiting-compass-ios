import SwiftUI

struct ShareFormView: View {
  @Bindable var model: ShareFormModel
  let onCancel: () -> Void
  let onSaved: () -> Void

  var body: some View {
    NavigationStack {
      content
        .navigationTitle("Save for review")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button(isBlocked ? "Close" : "Cancel", action: onCancel)
          }
          if model.stage == .ready {
            ToolbarItem(placement: .confirmationAction) {
              Button("Save") {
                if model.save() { onSaved() }
              }
            }
          }
        }
    }
    .tint(Color.accentPrimary)
  }

  private var isBlocked: Bool {
    if case .blocked = model.stage { return true }
    return false
  }

  @ViewBuilder
  private var content: some View {
    switch model.stage {
    case .loading:
      ProgressView("Loading")
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    case .ready:
      form
    case .blocked(let blocker):
      ContentUnavailableView(blocker.title, systemImage: blocker.icon, description: Text(blocker.detail))
    }
  }

  @ViewBuilder
  private var form: some View {
    Form {
      Section {
        if model.kinds.count > 1 {
          Picker("Save as", selection: $model.kind) {
            ForEach(model.kinds, id: \.self) { Text($0.label).tag($0) }
          }
        } else {
          LabeledContent("Save as", value: model.kind.label)
        }
        TextField("Title", text: $model.title, axis: .vertical)
          .accessibilityLabel("Title")
      } footer: {
        Text("It waits in Shared items in the app. Nothing is added until you review it there.")
      }
      if let errorText = model.errorText {
        Section {
          Label(errorText, systemImage: "exclamationmark.triangle")
            .foregroundStyle(Color.errorRed)
        }
      }
    }
    .onChange(of: model.errorText) { _, errorText in
      if let errorText { AccessibilityNotification.Announcement(errorText).post() }
    }
  }
}

private extension ShareFormModel.Blocker {
  var title: String {
    switch self {
    case .signedOut: return String(localized: "Sign in first")
    case .switchedOff: return String(localized: "Temporarily unavailable")
    case .unreadable: return String(localized: "This can't be saved")
    case .tooLarge: return String(localized: "This PDF is too large")
    case .pdfInSafari: return String(localized: "Save this PDF to Files first")
    }
  }

  var detail: String {
    switch self {
    case .signedOut:
      return String(localized: "Open The Recruiting Compass, make sure you're signed in, then share this again.")
    case .switchedOff: return String(localized: "This feature is turned off right now. Please check back soon.")
    case .unreadable: return String(localized: "You can share web pages, links, and PDFs to The Recruiting Compass.")
    case .tooLarge: return String(localized: "Documents can be up to 100 MB. Try a smaller copy.")
    case .pdfInSafari:
      return String(localized: "Safari doesn't pass on PDFs. Tap Share, then Save to Files. Then share it from the Files app.")
    }
  }

  var icon: String {
    switch self {
    case .signedOut: return "person.crop.circle.badge.questionmark"
    case .switchedOff: return "pause.circle"
    case .unreadable: return "questionmark.folder"
    case .tooLarge: return "doc.badge.ellipsis"
    case .pdfInSafari: return "folder"
    }
  }
}
