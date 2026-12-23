import SwiftUI

struct RecommendationLetterForm: View {
  private let isNew: Bool
  private let original: RecommendationLetterDraft
  /// Returns what went wrong, or nil once saved.
  private let onSave: (RecommendationLetterDraft) async -> String?

  @State private var draft: RecommendationLetterDraft
  @State private var isSaving = false
  @State private var saveError: String?
  @Environment(\.dismiss) private var dismiss

  init(letter: RecommendationLetter?, onSave: @escaping (RecommendationLetterDraft) async -> String?) {
    isNew = letter == nil
    original = letter.map(RecommendationLetterDraft.init) ?? RecommendationLetterDraft()
    self.onSave = onSave
    _draft = State(initialValue: original)
  }

  var body: some View {
    NavigationStack {
      Form {
        if let saveError {
          Section { Label(saveError, systemImage: "exclamationmark.triangle").foregroundStyle(Color.errorRed) }
        }
        writerSection
        Section {
          Picker("Status", selection: $draft.status) {
            ForEach(LetterStatus.selectableCases) { Text($0.displayName).tag($0) }
            if original.status == .unknown { Text(LetterStatus.unknown.displayName).tag(LetterStatus.unknown) }
          }
          OptionalDateRow(title: String(localized: "Requested date"), date: $draft.requestedDate)
          OptionalDateRow(title: String(localized: "Due date"), date: $draft.dueDate)
          OptionalDateRow(title: String(localized: "Received date"), date: $draft.receivedDate)
        } header: {
          Text("Request")
        } footer: {
          Text("Reminders before the due date are sent only while the status is Requested.")
        }
        Section("Notes") {
          TextField("Follow-up notes or special instructions", text: $draft.notes, axis: .vertical)
            .lineLimit(3...8)
            .accessibilityLabel(String(localized: "Notes"))
        }
      }
      .navigationTitle(isNew ? "Request letter" : "Update letter")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar { toolbar }
      .interactiveDismissDisabled(isSaving || draft != original)
    }
  }

  @ViewBuilder
  private var writerSection: some View {
    Section {
      LabeledContent("Name") {
        TextField("Required", text: $draft.writerName)
          .multilineTextAlignment(.trailing)
          .textContentType(.name)
          .accessibilityLabel(String(localized: "Writer name, required"))
          .accessibilityIdentifier("letter_writer_name")
      }
      LabeledContent("Title") {
        TextField("Head Coach", text: $draft.writerTitle)
          .multilineTextAlignment(.trailing)
          .accessibilityLabel(String(localized: "Writer title"))
      }
      LabeledContent("Relationship") {
        TextField("Teacher", text: $draft.relationship)
          .multilineTextAlignment(.trailing)
          .accessibilityLabel(String(localized: "Relationship"))
      }
      LabeledContent("Email") {
        TextField("Optional", text: $draft.writerEmail)
          .multilineTextAlignment(.trailing)
          .textContentType(.emailAddress)
          .keyboardType(.emailAddress)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
          .accessibilityLabel(String(localized: "Writer email"))
      }
    } header: {
      Text("Writer")
    } footer: {
      if let error = draft.emailError { Text(error).foregroundStyle(Color.errorRed) }
    }
  }

  @ToolbarContentBuilder
  private var toolbar: some ToolbarContent {
    ToolbarItem(placement: .cancellationAction) {
      Button("Cancel") { dismiss() }.disabled(isSaving)
    }
    ToolbarItem(placement: .confirmationAction) {
      if isSaving {
        ProgressView().accessibilityLabel(String(localized: "Saving letter"))
      } else {
        Button("Save", action: save).disabled(!draft.canSave)
      }
    }
  }

  private func save() {
    isSaving = true
    Task {
      saveError = await onSave(draft)
      isSaving = false
    }
  }
}

/// A date that can be left out: the switch adds or removes it.
private struct OptionalDateRow: View {
  let title: String
  @Binding var date: Date?

  var body: some View {
    Toggle(title, isOn: Binding(get: { date != nil }, set: { date = $0 ? .now : nil }))
    if let picked = date {
      DatePicker(
        title, selection: Binding(get: { picked }, set: { date = $0 }), displayedComponents: .date)
        .labelsHidden()
        .accessibilityLabel(title)
    }
  }
}
