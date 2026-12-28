import Foundation
import OSLog
import Supabase

private let logger = Logger(
  subsystem: "com.chrisandrikanich.TheRecruitingCompass",
  category: "CommunicationTemplatesService"
)

/// True when an error indicates the templates table is absent (feature-flag-off tolerance).
/// Web returns [] on PGRST205; mirror that so an un-migrated backend degrades, not crashes.
func isMissingTableError(_ error: Error) -> Bool {
  let text = error.localizedDescription.lowercased()
  return text.contains("pgrst205")
    || (text.contains("communication_templates") && text.contains("does not exist"))
}

protocol CommunicationTemplatesServicing: Sendable {
  func fetchTemplates() async throws -> [CommunicationTemplate]
  /// The intro and the update, by slug.
  func fetchAssembledMessages() async throws -> [String: AssembledMessage]
  func createTemplate(formData: TemplateFormData) async throws -> CommunicationTemplate
  func updateTemplate(id: String, formData: TemplateFormData) async throws -> CommunicationTemplate
  func deleteTemplate(id: String) async throws
}

private struct TemplatePayload: Encodable {
  let name: String
  let type: String?
  let body: String
  let userId: String
  let familyUnitId: String?

  enum CodingKeys: String, CodingKey {
    case name, type, body
    case userId = "user_id"
    case familyUnitId = "family_unit_id"
  }
}

/// Payload for update only; omits user_id so ownership is not changed.
struct TemplateUpdatePayload: Encodable {
  let name: String
  let type: String?
  let body: String
}

final class CommunicationTemplatesServiceImpl: CommunicationTemplatesServicing, Sendable {
  private let supabaseManager: SupabaseManager

  init(supabaseManager: SupabaseManager = .shared) {
    self.supabaseManager = supabaseManager
  }

  func fetchTemplates() async throws -> [CommunicationTemplate] {
    logger.debug("Fetching communication templates")
    do {
      // Templates are family-scoped (a parent proofreads what the player sends).
      // RLS enforces the same scope; this filter keeps the payload tight and still
      // returns predefined/global built-ins (family_unit_id NULL) via the OR.
      let familyUnitId = await Self.activeFamilyUnitId()
      let orFilter = familyUnitId.map { "family_unit_id.eq.\($0),is_predefined.eq.true" }
        ?? "is_predefined.eq.true"
      let templates: [CommunicationTemplate] = try await supabaseManager.client
        .from("communication_templates")
        .select()
        .or(orFilter)
        .order("updated_at", ascending: false)
        .execute()
        .value
      logger.info("Fetched \(templates.count) templates")
      return templates
    } catch {
      if isMissingTableError(error) {
        logger.warning("communication_templates table absent; returning [] (fail-soft)")
        return []
      }
      logger.error("fetchTemplates failed: \(error.localizedDescription)")
      throw error
    }
  }

  func fetchAssembledMessages() async throws -> [String: AssembledMessage] {
    struct Row: Decodable {
      let slug: String
      let subject: String
      let body: String
      let requiredVariables: [String]
      enum CodingKeys: String, CodingKey {
        case slug, subject, body
        case requiredVariables = "required_variables"
      }
    }
    let rows: [Row] = try await supabaseManager.client
      .from("assembled_messages").select("slug, subject, body, required_variables").execute().value
    return rows.reduce(into: [:]) { messages, row in
      messages[row.slug] = AssembledMessage(
        subject: row.subject, body: row.body, requiredVariables: row.requiredVariables)
    }
  }

  func createTemplate(formData: TemplateFormData) async throws -> CommunicationTemplate {
    logger.debug("Creating template: \(formData.name)")
    do {
      let session = try await supabaseManager.client.auth.session
      let userId = session.user.id.uuidString
      let familyUnitId = try FamilyUnitID.require(await Self.activeFamilyUnitId())
      let payload = makePayload(
        from: formData,
        userId: userId,
        familyUnitId: familyUnitId
      )
      let template: CommunicationTemplate = try await supabaseManager.client
        .from("communication_templates")
        .insert(payload)
        .select()
        .single()
        .execute()
        .value
      logger.info("Created template: \(template.id)")
      return template
    } catch {
      logger.error("createTemplate failed: \(error.localizedDescription)")
      throw error
    }
  }

  func updateTemplate(id: String, formData: TemplateFormData) async throws -> CommunicationTemplate {
    logger.debug("Updating template: \(id)")
    do {
      let payload = makeUpdatePayload(from: formData)
      let template: CommunicationTemplate = try await supabaseManager.client
        .from("communication_templates")
        .update(payload)
        .eq("id", value: id)
        .select()
        .single()
        .execute()
        .value
      logger.info("Updated template: \(id)")
      return template
    } catch {
      logger.error("updateTemplate \(id) failed: \(error.localizedDescription)")
      throw error
    }
  }

  func deleteTemplate(id: String) async throws {
    logger.debug("Deleting template: \(id)")
    do {
      try await supabaseManager.client
        .from("communication_templates")
        .delete()
        .eq("id", value: id)
        .executeChangingRows()
      logger.info("Deleted template: \(id)")
    } catch {
      logger.error("deleteTemplate \(id) failed: \(error.localizedDescription)")
      throw error
    }
  }

  private func makePayload(
    from formData: TemplateFormData,
    userId: String,
    familyUnitId: String?
  ) -> TemplatePayload {
    assert(formData.type != .unknown, "TemplateType.unknown is decode-only")
    return TemplatePayload(
      name: formData.name.trimmingCharacters(in: .whitespaces),
      type: formData.type.serverValue,
      body: formData.body,
      userId: userId,
      familyUnitId: familyUnitId
    )
  }

  /// Resolves the caller's active family unit id off the main actor. Mirrors how
  /// every other family-scoped iOS service reads `FamilyManager` (interactions,
  /// offers). Nil when unresolved: reads fall back to predefined-only, creates refuse.
  private static func activeFamilyUnitId() async -> String? {
    await MainActor.run { FamilyManager.shared.resolvedFamilyUnitId }
  }

  private func makeUpdatePayload(from formData: TemplateFormData) -> TemplateUpdatePayload {
    Self.updatePayload(from: formData)
  }

  /// Omits `type` for an `.unknown` template so editing the name/body never overwrites the server's value.
  static func updatePayload(from formData: TemplateFormData) -> TemplateUpdatePayload {
    TemplateUpdatePayload(
      name: formData.name.trimmingCharacters(in: .whitespaces),
      type: formData.type.serverValue,
      body: formData.body
    )
  }
}
