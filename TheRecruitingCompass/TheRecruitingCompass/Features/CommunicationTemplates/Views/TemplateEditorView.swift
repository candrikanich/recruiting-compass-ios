import SwiftUI

struct TemplateEditorView: View {
  @Bindable var viewModel: CommunicationTemplatesViewModel
  @FocusState private var bodyFieldFocused: Bool

  var isEditing: Bool { viewModel.editingTemplate != nil }

  var saveButtonLabel: String {
    isEditing ? String(localized: "Save changes") : String(localized: "Save template")
  }

  private var title: String {
    isEditing ? "Edit Template" : "Create Template"
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        if let error = viewModel.errorMessage {
          InlineErrorView(message: error, onRetry: { Task { await viewModel.saveTemplate() } })
        }
        if viewModel.isCustomizingPredefined {
          predefinedCopyBanner
        }
        nameField
        typePicker
        bodyEditor
        variablesGuide
        actionButtons
      }
      .padding()
    }
    .accessibilityIdentifier("templateEditorView")
  }

  @ViewBuilder
  private var predefinedCopyBanner: some View {
    HStack(alignment: .top, spacing: 8) {
      Image(systemName: "doc.on.doc")
        .foregroundStyle(Color.accentPrimary)
        .accessibilityHidden(true)
      Text("You're customizing a copy. The built-in template stays unchanged; Save creates your own editable version.")
        .font(.brand(.caption))
        .foregroundStyle(.secondary)
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.accentPrimary.opacity(0.08))
    .clipShape(RoundedRectangle(cornerRadius: 10))
    .accessibilityElement(children: .combine)
  }

  @ViewBuilder
  private var nameField: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text("Template name")
        .font(.brand(.subheadline, weight: .medium))
        .foregroundStyle(.primary)

      TextField("e.g. Initial Contact Email", text: $viewModel.formData.name)
        .textFieldStyle(.roundedBorder)
        .accessibilityLabel(String(localized: "Template name"))
        .accessibilityIdentifier("templateEditor.nameField")
    }
  }

  @ViewBuilder
  private var typePicker: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text("Template type")
        .font(.brand(.subheadline, weight: .medium))
        .foregroundStyle(.primary)

      Picker("Type", selection: $viewModel.formData.type) {
        ForEach(TemplateType.selectable, id: \.self) { type in
          Text(type.displayName).tag(type)
        }
      }
      .pickerStyle(.segmented)
      .accessibilityLabel(String(localized: "Template Type"))
      .accessibilityIdentifier("templateEditor.typePicker")
    }
  }

  @ViewBuilder
  private var bodyEditor: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text("Body")
        .font(.brand(.subheadline, weight: .medium))
        .foregroundStyle(.primary)

      TextEditor(text: $viewModel.formData.body)
        .frame(minHeight: 200)
        .padding(4)
        .overlay {
          RoundedRectangle(cornerRadius: 8)
            .stroke(Color(.systemGray4), lineWidth: 1)
        }
        .focused($bodyFieldFocused)
        .accessibilityLabel(String(localized: "Template body"))
        .accessibilityIdentifier("templateEditor.bodyEditor")
    }
  }

  @ViewBuilder
  private var variablesGuide: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("Available variables")
        .font(.brand(.subheadline, weight: .medium))
        .foregroundStyle(.primary)

      Text("Tap a variable to insert it into the body.")
        .font(.brand(.caption))
        .foregroundStyle(.secondary)

      FlowLayout(spacing: 8) {
        ForEach(TemplateVariable.all, id: \.key) { variable in
          Button {
            viewModel.formData.body.append("{{" + variable.key + "}}")
            bodyFieldFocused = true
          } label: {
            Text("{{" + variable.key + "}}")
              .font(.brand(.caption).monospaced())
              .padding(.horizontal, 10)
              .padding(.vertical, 6)
              .background(Color.accentPrimary.opacity(0.1))
              .clipShape(Capsule())
          }
          .buttonStyle(.plainTapTarget)
          .accessibilityLabel(String(localized: "Insert \(variable.name) variable"))
        }
      }
    }
    .padding()
    .background(Color(.tertiarySystemBackground))
    .clipShape(RoundedRectangle(cornerRadius: 12))
  }

  @ViewBuilder
  private var actionButtons: some View {
    VStack(spacing: 12) {
      Button {
        Task { await viewModel.saveTemplate() }
      } label: {
        Text(saveButtonLabel)
          .font(.brand(.body, weight: .semibold))
          .foregroundStyle(.white)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 14)
          .background(viewModel.canSave ? Color.accentFill : Color.Brand.slate500)
          .clipShape(RoundedRectangle(cornerRadius: 12))
      }
      .disabled(!viewModel.canSave)
      .accessibilityLabel(saveButtonLabel)
      .accessibilityIdentifier("templateEditor.saveButton")

      Button {
        viewModel.cancelEdit()
      } label: {
        Text("Cancel")
          .font(.brand(.body))
          .foregroundStyle(.secondary)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 14)
      }
      .accessibilityLabel(String(localized: "Cancel"))
      .accessibilityIdentifier("templateEditor.cancelButton")

      if isEditing, let editingTemplate = viewModel.editingTemplate {
        Button(role: .destructive) {
          viewModel.confirmDelete(id: editingTemplate.id)
        } label: {
          Text("Delete template")
            .font(.brand(.body, weight: .medium))
            .foregroundStyle(Color.errorRed)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
        }
        .accessibilityLabel(String(localized: "Delete Template"))
        .accessibilityIdentifier("templateEditor.deleteButton")
      }
    }
  }
}
