import Foundation
import Observation
import OSLog

private let logger = Logger(
  subsystem: "com.chrisandrikanich.TheRecruitingCompass",
  category: "CommunicationTemplatesViewModel"
)

@Observable
@MainActor
final class CommunicationTemplatesViewModel {

  nonisolated deinit {}

  enum Tab: String, CaseIterable {
    case list
    case create
  }

  var templates: [CommunicationTemplate] = [] {
    didSet { recomputeFilteredTemplates() }
  }
  var isLoading = false
  var isSaving = false
  let writeGate = WriteGate()
  var errorMessage: String?
  var activeTab: Tab = .list
  var filterType: TemplateType? {
    didSet { recomputeFilteredTemplates() }
  }
  var editingTemplate: CommunicationTemplate?
  /// True when the editor holds a working copy of a predefined (global) template.
  /// Predefined rows aren't owned by the user, so RLS blocks UPDATE; instead we
  /// save the edits as a new user-owned template. Drives the editor's "copy" banner.
  var isCustomizingPredefined = false
  var formData = TemplateFormData()
  var showDeleteConfirmation = false
  var templateToDeleteId: String?
  var searchQuery = "" {
    didSet { recomputeFilteredTemplates() }
  }

  private let service: any CommunicationTemplatesServicing

  /// Cached derived list — recomputed via `recomputeFilteredTemplates()` whenever
  /// `templates`, `filterType`, or `searchQuery` change. Do not compute this
  /// inline elsewhere; it would go stale silently.
  private(set) var filteredTemplates: [CommunicationTemplate] = []

  private func recomputeFilteredTemplates() {
    var result = templates
    if let filterType {
      result = result.filter { $0.type == filterType }
    }
    if !searchQuery.isEmpty {
      result = result.filter {
        $0.name.localizedStandardContains(searchQuery) || $0.body.localizedStandardContains(searchQuery)
      }
    }
    filteredTemplates = result
  }

  var typeCounts: [TemplateType?: Int] {
    var counts: [TemplateType?: Int] = [nil: templates.count]
    for type in TemplateType.selectable {
      counts[type] = templates.count(where: { $0.type == type })
    }
    return counts
  }

  init(service: (any CommunicationTemplatesServicing)? = nil) {
    self.service = service ?? CommunicationTemplatesServiceImpl()
  }

  func loadTemplates() async {
    isLoading = true
    errorMessage = nil
    defer { isLoading = false }

    do {
      templates = try await service.fetchTemplates()
      logger.info("Loaded \(self.templates.count) templates")
    } catch {
      logger.error("Failed to load templates: \(error.localizedDescription)")
      errorMessage = "Failed to load templates. Please try again."
    }
  }

  /// Creating needs a real type (INSERT, NOT NULL); editing an existing template may keep an `.unknown`
  /// type because the update payload omits it and the server keeps its value.
  var canSave: Bool {
    formData.isValid && (editingTemplate != nil || formData.type != .unknown)
  }

  func saveTemplate() async {
    guard await !writeGate.blocksWrite() else { return }
    guard canSave else { return }

    errorMessage = nil
    isSaving = true
    defer { isSaving = false }

    do {
      if let editing = editingTemplate {
        let updated = try await service.updateTemplate(id: editing.id, formData: formData)
        if let index = templates.firstIndex(where: { $0.id == editing.id }) {
          templates[index] = updated
        }
        logger.info("Updated template: \(editing.id)")
      } else {
        let created = try await service.createTemplate(formData: formData)
        templates.insert(created, at: 0)
        logger.info("Created template: \(created.id)")
      }
      resetEditor()
      activeTab = .list
    } catch {
      logger.error("Failed to save template: \(error.localizedDescription)")
      errorMessage = await writeGate.explanation(for: error) ?? "Failed to save template. Please try again."
    }
  }

  func confirmDelete(id: String) {
    guard !writeGate.blocksWrite() else { return }
    templateToDeleteId = id
    showDeleteConfirmation = true
  }

  func executeDelete() async {
    guard await !writeGate.blocksWrite() else { return }
    guard let id = templateToDeleteId else { return }

    do {
      try await service.deleteTemplate(id: id)
      templates.removeAll { $0.id == id }
      resetEditor()
      activeTab = .list
      logger.info("Deleted template: \(id)")
    } catch {
      logger.error("Failed to delete template: \(error.localizedDescription)")
      errorMessage = await writeGate.explanation(for: error) ?? "Failed to delete template. Please try again."
    }

    templateToDeleteId = nil
    showDeleteConfirmation = false
  }

  func startEditing(template: CommunicationTemplate) {
    guard !writeGate.blocksWrite() else { return }
    errorMessage = nil
    if template.isPredefined == true {
      // Global template — not user-owned, so it can't be updated in place.
      // Seed the editor with a copy that Save persists as a new owned template.
      editingTemplate = nil
      isCustomizingPredefined = true
      var data = TemplateFormData(from: template)
      data.name = String(localized: "Copy of \(template.name)")
      // A new server type shows up in global templates first; the copy is an INSERT, which needs a real type.
      if data.type == .unknown { data.type = .email }
      formData = data
    } else {
      editingTemplate = template
      isCustomizingPredefined = false
      formData = TemplateFormData(from: template)
    }
    activeTab = .create
  }

  func cancelEdit() {
    resetEditor()
    activeTab = .list
  }

  func switchToCreateTab() {
    guard !writeGate.blocksWrite() else { return }
    errorMessage = nil
    resetEditor()
    activeTab = .create
  }

  func selectFilter(_ type: TemplateType?) {
    filterType = type
  }

  private func resetEditor() {
    editingTemplate = nil
    isCustomizingPredefined = false
    formData = TemplateFormData()
  }

}
