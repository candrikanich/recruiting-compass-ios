import SwiftUI

/// What's worth having in place before a first message. Mirrors web `ReadinessCheck.vue`.
struct ReadinessCheck: View {
  let readiness: OutreachReadinessViewModel
  @Binding var profilePage: ProfilePage?
  @Binding var showsMetrics: Bool

  var body: some View {
    let items = readiness.items
    if !items.isEmpty {
      let hasOpen = items.contains { $0.state == .open }
      VStack(alignment: .leading, spacing: 12) {
        VStack(alignment: .leading, spacing: 2) {
          Text(hasOpen ? "Worth doing first" : "You've got the basics covered")
            .font(.brand(.headline))
            .accessibilityAddTraits(.isHeader)
          if hasOpen {
            Text("Coaches often look for these. You can still write without them.")
              .font(.brand(.caption))
              .foregroundStyle(.secondary)
          }
        }
        ForEach(items) { item in
          row(item)
        }
        if readiness.saveFailed {
          Text("Couldn't save that. Try again.")
            .font(.brand(.subheadline))
            .foregroundStyle(Color.errorRed)
            .accessibilityIdentifier("readinessSaveFailed")
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding()
      .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(uiColor: .separator)))
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("readinessCheck")
      .onChange(of: readiness.saveFailed) { _, failed in
        if failed {
          AccessibilityNotification.Announcement(String(localized: "Couldn't save that. Try again.")).post()
        }
      }
    }
  }

  private func row(_ item: ReadinessItem) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 12) {
      Image(systemName: item.state.symbol)
        .foregroundStyle(item.state == .done ? Color.accentPrimary : Color.secondary)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 0) {
        VStack(alignment: .leading, spacing: 2) {
          Text(item.state == .notApplicable ? String(localized: "\(item.title) · Not applicable") : item.title)
            .font(.brand(.body, weight: item.state == .open ? .medium : .regular))
            .foregroundStyle(item.state == .open ? Color.primary : Color.secondary)
          if !item.detail.isEmpty {
            Text(detail(item))
              .font(.brand(.caption))
              .foregroundStyle(.secondary)
          }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
          [item.state.label, item.title, detail(item)].filter { !$0.isEmpty }.joined(separator: ". "))
        actions(item)
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("readiness-\(item.key.rawValue)")
  }

  private func detail(_ item: ReadinessItem) -> String {
    item.key == .programNote && item.state == .open
      ? String(localized: "\(item.detail) You'll find it below.") : item.detail
  }

  /// Side by side, or stacked when large text doesn't fit.
  private func actions(_ item: ReadinessItem) -> some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 20) { buttons(item) }
      VStack(alignment: .leading, spacing: 0) { buttons(item) }
    }
  }

  @ViewBuilder
  private func buttons(_ item: ReadinessItem) -> some View {
    if item.state == .open, let fix = item.fix {
      button(String(localized: "Add it"), for: item) { open(fix) }
        .accessibilityIdentifier("readinessFix-\(item.key.rawValue)")
    }
    if readiness.canSkip(item) {
      let isSkipped = item.state == .notApplicable
      button(isSkipped ? String(localized: "Use this after all") : String(localized: "Doesn't apply"), for: item) {
        Task { await readiness.setApplies(item.key, isSkipped) }
      }
      .disabled(readiness.isSaving)
      .accessibilityIdentifier("readinessSkip-\(item.key.rawValue)")
    }
  }

  private func open(_ fix: ReadinessItem.Fix) {
    switch fix {
    case .profile(let page): profilePage = page
    case .metrics: showsMetrics = true
    }
  }

  private func button(_ title: String, for item: ReadinessItem, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title)
        .font(.brand(.subheadline, weight: .medium))
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
    .accessibilityLabel("\(title): \(item.title)")
  }
}

private extension ReadinessItem.State {
  var symbol: String {
    switch self {
    case .done: return "checkmark.circle.fill"
    case .open: return "plus.circle.fill"
    case .notApplicable: return "minus.circle.fill"
    }
  }

  var label: String {
    switch self {
    case .done: return String(localized: "Done")
    case .open: return String(localized: "To do")
    case .notApplicable: return String(localized: "Not applicable")
    }
  }
}
