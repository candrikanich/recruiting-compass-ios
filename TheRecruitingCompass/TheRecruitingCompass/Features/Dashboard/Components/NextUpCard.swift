import SwiftUI

/// First thing on Home: the one ranked list of what to do. Mirrors the web dashboard's Next up card. Setup steps,
/// action items and the grade's tasks used to be three separate lists; each keeps what it could do.
struct NextUpCard: View {
  /// The timeline's part of the card, so what a new account sees is decided (and tested) outside the view.
  struct Summary {
    /// `nil` until the phase is known: the freshman default must never pass for the athlete's grade.
    let phase: TimelinePhase?
    /// Loaded, but there is no graduation year to work the school year out from.
    var needsGraduationYear = false
    /// `nil` hides it entirely.
    let pace: PaceRow.Pace?
    let favoriteSchoolName: String?
    let nextSteps: [WhatMattersItem]
    /// A failed phase or steps fetch: say so instead of showing another grade's steps.
    let stepsUnavailable: Bool
  }

  struct Actions {
    var openItem: (NextUpItem) -> Void = { _ in }
    var dismiss: (Suggestion) -> Void = { _ in }
    var complete: (Suggestion) -> Void = { _ in }
    /// Releases items the server still holds back.
    var releaseQueued: () -> Void = {}
    var retry: () -> Void = {}
    var hideSetup: () -> Void = {}
    var showSetup: () -> Void = {}
    var viewTimeline: () -> Void = {}
    var openPace: (PaceAction) -> Void = { _ in }
    var addGraduationYear: () -> Void = {}
    /// "Got it" on the explanation of how the plan works.
    var dismissIntro: () -> Void = {}
  }

  let summary: Summary
  let content: NextUpContent
  var queuedCount = 0
  var isReleasing = false
  var releaseFailed = false
  /// Set when a parent is looking at their athlete's list.
  var parentViewingAthleteName: String?
  /// A parent keeps this after leaving the athlete's view, when there is no name to show.
  var isParent = false
  /// Whether the explanation still has to be shown once. The school year opens it again either way.
  var showsIntro = false
  let actions: Actions

  @State private var isExpanded = false
  /// Set once someone opens or closes it here; until then `showsIntro` decides.
  @State private var introOverride: Bool?
  @AccessibilityFocusState private var isYearFocused: Bool
  @State private var helpFor: Suggestion?
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  static let collapsedCount = 3

  private var visibleItems: [NextUpItem] {
    isExpanded ? content.items : Array(content.items.prefix(Self.collapsedCount))
  }
  private var isIntroOpen: Bool {
    (summary.phase != nil || summary.needsGraduationYear) && (introOverride ?? showsIntro)
  }
  private var moreCount: Int { content.items.count - visibleItems.count + queuedCount }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      header

      if let pace = summary.pace {
        PaceRow(pace: pace) { actions.openPace(pace.action) }
      }

      if let favoriteSchoolName = summary.favoriteSchoolName {
        (Text("Your top school: ") + Text(favoriteSchoolName).fontWeight(.semibold))
          .font(.brand(.subheadline))
          .foregroundStyle(Color.secondaryText)
      }

      if isIntroOpen {
        YearPlanIntro(
          phase: summary.phase, showsPace: summary.pace != nil, isParent: isParent,
          athleteName: parentViewingAthleteName
        ) {
          introOverride = false
          isYearFocused = true
          actions.dismissIntro()
        }
      }

      if content.isLoading {
        loadingRows
      } else {
        list
        footer
      }
    }
    .padding()
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.Surface.card)
    .clipShape(.rect(cornerRadius: 12))
    .brandShadowSm()
    .sheet(item: $helpFor) { suggestion in
      SuggestionHelpModal(ruleType: suggestion.ruleType, urgency: suggestion.urgency)
    }
    .onChange(of: isReleasing) { _, busy in
      if !busy, !releaseFailed { announceShown() }
    }
  }

  // MARK: - Header

  @ViewBuilder
  private var header: some View {
    let isLarge = dynamicTypeSize.isAccessibilitySize
    let layout = isLarge
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
      : AnyLayout(HStackLayout(spacing: 10))
    layout {
      Text("Next up")
        .font(.brand(.headline))
        .accessibilityAddTraits(.isHeader)
      if let phase = summary.phase {
        yearButton(phase)
      } else if summary.needsGraduationYear {
        AddGraduationYearButton(action: actions.addGraduationYear)
          .accessibilityFocused($isYearFocused)
      }
      if !isLarge {
        Spacer(minLength: 0)
      }
      Button(action: actions.viewTimeline) {
        HStack(spacing: 3) {
          Text("Timeline")
          Image(systemName: "arrow.right")
            .accessibilityHidden(true)
        }
        .font(.brand(.caption, weight: .semibold))
        .foregroundStyle(Color.accentPrimary)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel("View timeline")
      .fixedSize()
    }
  }

  private func yearButton(_ phase: TimelinePhase) -> some View {
    let color = Self.badgeColor(for: phase)
    return Button {
      introOverride = !isIntroOpen
    } label: {
      HStack(spacing: 4) {
        Text(phase.displayLabel)
        Image(systemName: "questionmark.circle")
          .accessibilityHidden(true)
      }
      .font(.brand(.caption, weight: .semibold))
      .foregroundStyle(color)
      .padding(.horizontal, 12)
      .padding(.vertical, 6)
      .background(color.opacity(0.15))
      .clipShape(Capsule())
      .frame(minHeight: 44)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityFocused($isYearFocused)
    .accessibilityLabel(phase.displayLabel)
    .accessibilityHint(isIntroOpen
      ? String(localized: "Hides how your plan works")
      : String(localized: "Shows how your plan works"))
    .accessibilityIdentifier("year-badge")
  }

  /// Phase badge tint, matching web's per-phase badge colors.
  private static func badgeColor(for phase: TimelinePhase) -> Color {
    switch phase {
    case .freshman: return .successGreen
    case .sophomore: return .accentPrimary
    case .junior: return Color.Category.gold
    case .senior: return Color(hex: "F59E0B")
    case .committed: return .successGreen
    case .unknown: return .secondary
    }
  }

  // MARK: - List

  @ViewBuilder
  private var loadingRows: some View {
    VStack(spacing: 10) {
      ForEach(0..<Self.collapsedCount, id: \.self) { index in
        RoundedRectangle(cornerRadius: 10)
          .fill(Color(.secondarySystemBackground))
          .frame(height: index == 0 ? 96 : 56)
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Loading your next steps")
  }

  @ViewBuilder
  private var list: some View {
    if let name = parentViewingAthleteName, !content.items.isEmpty {
      Text("These steps are for \(name). Work through them together.")
        .font(.brand(.caption))
        .foregroundStyle(Color.secondaryText)
    }

    ForEach(Array(visibleItems.enumerated()), id: \.element.id) { index, item in
      NextUpRow(
        item: item,
        isMain: index == 0,
        onOpen: {
          RecordAnalytics.nextUpOpened(item, position: index + 1)
          actions.openItem(item)
        },
        onLearnMore: { helpFor = item.suggestion },
        onComplete: { item.suggestion.map(actions.complete) },
        onDismiss: { item.suggestion.map(actions.dismiss) }
      )
    }

    if content.hasFailure {
      failureLine
    } else if content.items.isEmpty, queuedCount == 0 {
      Text("You're all caught up. New steps show up here as things change.")
        .font(.brand(.subheadline))
        .foregroundStyle(Color.secondaryText)
    }
  }

  @ViewBuilder
  private var failureLine: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(content.items.isEmpty
        ? String(localized: "Couldn't load your next steps.")
        : String(localized: "Some items couldn't load."))
        .font(.brand(.subheadline))
        .foregroundStyle(Color.secondaryText)
      linkButton(String(localized: "Try again"), action: actions.retry)
    }
  }

  // MARK: - Footer

  @ViewBuilder
  private var footer: some View {
    if moreCount > 0 {
      linkButton(
        isReleasing ? String(localized: "Loading...") : String(localized: "Show \(moreCount) more"),
        action: showMore
      )
      .disabled(isReleasing)
      .accessibilityIdentifier("next-up-more")
    } else if isExpanded, content.items.count > Self.collapsedCount {
      linkButton(String(localized: "Show fewer")) { isExpanded = false }
    }
    if releaseFailed, !content.hasFailure {
      Text("Couldn't load more. Try again.")
        .font(.brand(.caption))
        .foregroundStyle(Color.errorRed)
    }
    if let setup = content.setup {
      setupLine(setup)
    }
  }

  @ViewBuilder
  private func setupLine(_ setup: NextUpContent.Setup) -> some View {
    if setup.isFinished {
      Text("Setup finished. Nice work!")
        .font(.brand(.caption))
        .foregroundStyle(Color.secondaryText)
    } else {
      let layout = dynamicTypeSize.isAccessibilitySize
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
        : AnyLayout(HStackLayout(spacing: 12))
      layout {
        Text("Setup: \(setup.doneCount) of \(setup.totalCount) done")
          .font(.brand(.caption))
          .foregroundStyle(Color.secondaryText)
          .accessibilityIdentifier("next-up-setup")
        linkButton(
          setup.isHidden ? String(localized: "Show setup steps") : String(localized: "Hide setup steps"),
          action: setup.isHidden ? actions.showSetup : actions.hideSetup
        )
      }
    }
  }

  private func linkButton(_ title: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title)
        .font(.brand(.caption, weight: .semibold))
        .foregroundStyle(Color.accentPrimary)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  private func showMore() {
    isExpanded = true
    if queuedCount > 0 {
      actions.releaseQueued()
    } else {
      announceShown()
    }
  }

  private func announceShown() {
    AccessibilityNotification.Announcement(String(localized: "Showing \(content.items.count) steps")).post()
  }
}

/// One item: the first is the main action with a full-width button, the rest are compact.
private struct NextUpRow: View {
  let item: NextUpItem
  let isMain: Bool
  let onOpen: () -> Void
  let onLearnMore: () -> Void
  let onComplete: () -> Void
  let onDismiss: () -> Void

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    let isStacked = isMain || dynamicTypeSize.isAccessibilitySize
    let layout = isStacked
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
      : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
    layout {
      details
        .frame(maxWidth: .infinity, alignment: .leading)
      NextUpActionButton(
        title: item.action, context: item.title, isMain: isMain, fillsWidth: isStacked, action: onOpen)
    }
    .padding(isMain ? 14 : 12)
    .background(isMain ? Color.accentPrimary.opacity(0.08) : Color(.secondarySystemBackground))
    .clipShape(.rect(cornerRadius: 10))
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("next-up-\(item.id)")
  }

  @ViewBuilder
  private var details: some View {
    VStack(alignment: .leading, spacing: 4) {
      if item.suggestion?.urgency == .high {
        Text("Urgent")
          .font(.brand(.caption2, weight: .semibold))
          .foregroundStyle(Color.errorRed)
      }
      Text(item.title)
        .font(isMain ? .brand(.headline) : .brand(.subheadline, weight: .medium))
        .foregroundStyle(.primary)
      if let why = item.why, !why.isEmpty {
        Text(why)
          .font(.brand(.caption))
          .foregroundStyle(Color.secondaryText)
      }
      if item.suggestion != nil {
        suggestionLinks
      }
    }
  }

  @ViewBuilder
  private var suggestionLinks: some View {
    let layout = dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
      : AnyLayout(HStackLayout(spacing: 16))
    layout {
      link(String(localized: "Learn more"), action: onLearnMore)
      link(String(localized: "Done"), action: onComplete)
      link(String(localized: "Dismiss"), action: onDismiss)
    }
  }

  private func link(_ title: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title)
        .font(.brand(.caption, weight: .medium))
        .foregroundStyle(Color.secondaryText)
        .underline()
        .lineLimit(1)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel("\(title): \(item.title)")
    .accessibilityInputLabels([title])
  }
}

/// The button on a Next up step; the main step's is filled.
struct NextUpActionButton: View {
  let title: String
  /// What the step is, so VoiceOver does not hear several identical "Add" buttons.
  let context: String
  let isMain: Bool
  let fillsWidth: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Text(title)
        .font(.brand(.subheadline, weight: .semibold))
        .foregroundStyle(isMain ? Color.white : Color.accentPrimary)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 14)
        .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: 44)
        .background(isMain ? Color.accentFill : Color.accentPrimary.opacity(0.12))
        .clipShape(.rect(cornerRadius: 8))
    }
    .buttonStyle(.plain)
    .fixedSize(horizontal: !fillsWidth, vertical: false)
    .accessibilityLabel("\(title): \(context)")
    .accessibilityInputLabels([title, context])
  }
}

#if DEBUG
#Preview("New athlete") {
  ScrollView {
    NextUpCard(
      summary: .init(phase: .junior, pace: nil, favoriteSchoolName: nil, nextSteps: [], stepsUnavailable: false),
      content: NextUpContent(.init(
        tasks: [WhatMattersItem(
          taskId: "1", title: "Take official SAT or ACT",
          whyItMatters: "Official test scores are required for college eligibility.",
          category: "academics", priority: 1, isRequired: true)],
        schoolCount: 0, coachCount: 0)),
      actions: .init()
    )
    .padding()
  }
}
#endif
