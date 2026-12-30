import SwiftUI

/// Picks the one detail that leads the subject line, with the subject as it will read.
/// Mirrors web `SubjectBuilder.vue`.
struct SubjectBuilder: View {
  let goals: MessageGoalsViewModel

  private var subject: String { goals.composer.cleanSubject }

  var body: some View {
    let standouts = goals.standouts
    VStack(alignment: .leading, spacing: 6) {
      Text("What should stand out in your subject line?")
        .font(.brand(.subheadline, weight: .medium))
        .accessibilityHidden(true)
      Picker("What should stand out in your subject line?", selection: Binding(
        get: { standouts.selected }, set: { id in goals.choose { $0.standout = id } })) {
        ForEach(standouts.options) { Text($0.text).tag($0.id) }
      }
      .pickerStyle(.menu)
      .frame(minHeight: 44)
      .accessibilityIdentifier("subjectStandout")
      VStack(alignment: .leading, spacing: 2) {
        Text("Subject")
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
        Text(subject)
          .font(.brand(.subheadline, weight: .semibold))
      }
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("subjectBuilderPreview")
      if SubjectStandout.mayTruncateOnPhone(subject) {
        Text("This may get cut off on a phone. A shorter detail helps coaches see all of it.")
          .font(.brand(.caption))
          .foregroundStyle(Color.warningOrange)
          .accessibilityIdentifier("subjectTooLong")
      }
    }
  }
}
