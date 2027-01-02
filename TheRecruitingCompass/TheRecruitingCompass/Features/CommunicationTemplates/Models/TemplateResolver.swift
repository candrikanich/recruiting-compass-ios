import Foundation

/// Pure `{{key}}` template renderer, ported from web `utils/templateResolver.ts`.
/// Known keys are substituted; unknown keys are left intact so callers can gate on them.
enum TemplateResolver {
  private static let tokenPattern = #"\{\{(\w+)\}\}"#

  static func render(_ body: String, values: [String: String]) -> String {
    guard let regex = try? NSRegularExpression(pattern: tokenPattern) else { return body }
    var result = body
    let full = NSRange(body.startIndex..., in: body)
    // Replace right-to-left so each replacement never shifts an as-yet-unprocessed range.
    for match in regex.matches(in: body, range: full).reversed() {
      guard let matchRange = Range(match.range, in: result),
            let keyRange = Range(match.range(at: 1), in: result) else { continue }
      let key = String(result[keyRange])
      if let value = values[key] {
        result.replaceSubrange(matchRange, with: value)
      }
    }
    return result
  }

  /// Render, then gracefully handle OPTIONAL unresolved tokens: strip the token, and if its
  /// line collapses to just a label + separators, drop the whole line. REQUIRED unresolved
  /// tokens are left intact so they still show in preview and gate the send.
  /// Mirrors web `renderClean` — keep the two byte-identical.
  static func renderClean(_ body: String, values: [String: String], requiredKeys: Set<String>) -> String {
    let gated = applyOptionalSegments(body, values: values)
    let rendered = render(gated, values: values)
    var kept: [String] = []
    for line in rendered.components(separatedBy: "\n") {
      let optional = findUnresolved(line).filter { !requiredKeys.contains($0) }
      guard !optional.isEmpty else { kept.append(line); continue }
      var cleaned = line
      for key in optional { cleaned = cleaned.replacingOccurrences(of: "{{\(key)}}", with: "") }
      if isLabelOnly(cleaned) { continue }
      kept.append(tidyLine(cleaned))
    }
    let joined = kept.joined(separator: "\n")
      .replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
    return joined.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private static let segmentPattern = #"\[\[([A-Za-z]\w*)\|([\s\S]*?)\]\]"#

  /// Optional segments: `[[gateKey|visible text]]`. The bracketed span is kept
  /// (unwrapped to its inner text, which may hold its own `{{tokens}}`) only when
  /// `gateKey` resolves to a non-empty value; otherwise the whole span is removed.
  /// The gate key itself is never printed — it just decides whether the prose
  /// survives. Lets a template drop a sentence like "…feedback on my film…" when
  /// there's no film, where the word "film" is prose with no token to strip.
  /// A blank gate in `requiredKeys` keeps its text too, so the blank shows in the message
  /// and holds the send until it's filled or reworded.
  /// Mirrors web `applyOptionalSegments` — keep the two byte-identical.
  static func applyOptionalSegments(
    _ body: String, values: [String: String], requiredKeys: Set<String> = []) -> String {
    guard let regex = try? NSRegularExpression(pattern: segmentPattern) else { return body }
    var result = body
    let full = NSRange(body.startIndex..., in: body)
    // Right-to-left so each replacement never shifts an as-yet-unprocessed range.
    for match in regex.matches(in: body, range: full).reversed() {
      guard let matchRange = Range(match.range, in: result),
            let gateRange = Range(match.range(at: 1), in: result),
            let textRange = Range(match.range(at: 2), in: result) else { continue }
      let gate = String(result[gateRange])
      let text = String(result[textRange])
      let kept = !(values[gate]?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        || requiredKeys.contains(gate)
      result.replaceSubrange(matchRange, with: kept ? text : "")
    }
    return result
  }

  /// Move text the athlete has edited from one event's details to another's. Whole template
  /// phrases are swapped first, so "in Akron, OH" goes when the new event has no place.
  /// Mirrors web `swapEventDetails`.
  static func swapEventDetails(
    in text: String, source: String, before: [String: String], after: [String: String],
    requiredKeys: Set<String> = []) -> String {
    let changed = TemplateComputed.perEventKeys.filter {
      before[$0] != nil && before[$0] != after[$0] && source.contains("{{\($0)}}")
    }
    guard !changed.isEmpty, let spans = try? NSRegularExpression(pattern: segmentPattern) else { return text }

    func fill(_ part: String, _ values: [String: String]) -> String {
      render(applyOptionalSegments(part, values: values, requiredKeys: requiredKeys), values: values)
    }
    var swaps: [String: String] = [:]
    for key in changed {
      if let old = before[key] { swaps[old] = after[key] ?? "{{\(key)}}" }
    }
    for match in spans.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
      guard let range = Range(match.range, in: source) else { continue }
      let span = String(source[range])
      if changed.contains(where: { span.contains("{{\($0)}}") }) { swaps[fill(span, before)] = fill(span, after) }
    }
    // The athlete's next event can be the one being swapped out; that line stays.
    for line in source.components(separatedBy: "\n") where line.contains("{{nextEvent") {
      swaps[fill(line, before)] = fill(line, before)
    }

    // One pass, longest first, so a replacement is never replaced again.
    let pattern = swaps.keys.filter { !$0.isEmpty }.sorted { $0.count > $1.count }.map { old in
      let lead = old.first.map(isWord) == true ? #"(?<!\w)"# : ""
      let trail = old.last.map(isWord) == true ? #"(?!\w)"# : ""
      return lead + NSRegularExpression.escapedPattern(for: old) + trail
    }.joined(separator: "|")
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
    var result = text
    for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
      guard let range = Range(match.range, in: result), let new = swaps[String(result[range])] else { continue }
      result.replaceSubrange(range, with: new)
    }
    return result
  }

  private static func isWord(_ character: Character) -> Bool {
    character.isLetter || character.isNumber || character == "_"
  }

  private static let lineSeparators = CharacterSet(charactersIn: " \t—-|,·•")

  /// True when — after removing a leading "Label:" and all separators/space — nothing
  /// meaningful remains, and no other `{{token}}` sits on the line.
  private static func isLabelOnly(_ line: String) -> Bool {
    if line.contains("{{") { return false }
    var probe = line
    if let r = probe.range(of: #"^\s*[A-Za-z][A-Za-z ]*:"#, options: .regularExpression) {
      probe.removeSubrange(r)
    }
    return probe.unicodeScalars.allSatisfy { lineSeparators.contains($0) }
  }

  /// Collapse runs of spaces and strip dangling leading/trailing separators.
  private static func tidyLine(_ line: String) -> String {
    var s = line.replacingOccurrences(of: #"[ \t]{2,}"#, with: " ", options: .regularExpression)
    s = s.replacingOccurrences(of: #"^[ \t—\-|,·•]+"#, with: "", options: .regularExpression)
    s = s.replacingOccurrences(of: #"[ \t—\-|,·•]+$"#, with: "", options: .regularExpression)
    return s
  }

  static func findUnresolved(_ text: String) -> [String] {
    guard let regex = try? NSRegularExpression(pattern: tokenPattern) else { return [] }
    var seen = Set<String>()
    var keys: [String] = []
    for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
      guard let keyRange = Range(match.range(at: 1), in: text) else { continue }
      let key = String(text[keyRange])
      if seen.insert(key).inserted { keys.append(key) }
    }
    return keys
  }

  // MARK: - Registry-driven resolution (Phase 2a)

  private static let knownTables: Set<String> = ["users", "schools", "coaches", "events"]

  /// COMPUTED formatter map, keyed by variable key (scalars + metrics).
  /// Event/derived values come through `ResolverContext.derived`, not this map (matches web).
  static let computed: [String: @Sendable (ResolverContext) -> String?] =
    TemplateComputed.scalars.merging(TemplateComputed.metrics) { a, _ in a }

  /// `column:<table>.<col>` (KNOWN_TABLES only), `pref:player.<key>`, or `pref:location.<key>`; else nil.
  static func resolveSourcePath(_ path: String?, _ ctx: ResolverContext) -> String? {
    guard let path else { return nil }
    if let body = path.stripping(prefix: "column:") {
      let parts = body.split(separator: ".", maxSplits: 1).map(String.init)
      guard parts.count == 2, knownTables.contains(parts[0]) else { return nil }
      return ctx.tables[parts[0]]?[parts[1]]
    }
    if let key = path.stripping(prefix: "pref:player.") {
      return ctx.prefs[key]
    }
    if let key = path.stripping(prefix: "pref:location.") {
      return ctx.locationPrefs[key]
    }
    return nil
  }

  /// Registry → resolved values map. Null/empty OMITTED (so `{{token}}` survives → gates send).
  static func buildValues(registry: [TemplateVariableDef], context ctx: ResolverContext) -> [String: String] {
    var values: [String: String] = [:]
    for def in registry {
      let resolved: String?
      switch def.sourceType {
      case .column:
        resolved = resolveSourcePath(def.sourcePath, ctx)
      case .authored:
        resolved = ctx.authored[def.key]
      case .computed, .system:
        resolved = computed[def.key]?(ctx) ?? ctx.derived[def.key]
      case .unknown:
        resolved = nil
      }
      if let resolved, !resolved.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        values[def.key] = resolved
      }
    }
    // The saved detail wins; a typed one fills the gap.
    for key in ["position", "hometownCity", "hometownState"] where values[key] == nil {
      values[key] = ctx.authored[key].nonBlankTrimmed
    }
    let event = TemplateComputed.eventDetailValues(ctx.selectedEvent, typed: ctx.authored, now: ctx.now)
    values.merge(event) { _, event in event }
    return values
  }
}

private extension String {
  func stripping(prefix: String) -> String? {
    hasPrefix(prefix) ? String(dropFirst(prefix.count)) : nil
  }
}
