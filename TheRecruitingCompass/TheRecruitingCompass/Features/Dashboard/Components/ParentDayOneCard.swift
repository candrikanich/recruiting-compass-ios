import SwiftUI

/// First thing on Home for a parent whose athlete has not joined: what they can do now, with the invite as one step
/// among the others, then the athlete's grade steps to read. No pace and no completed state: nothing here is the
/// athlete's yet.
struct ParentDayOneCard: View {
  enum Phase: Equatable {
    case loading, failed
    case ready([ParentDayOne.Step])

    /// - Parameter isInviteSettled: one is already out, or invites are turned off.
    static func resolve(
      stats: DashboardStats?, statsFailed: Bool, isAthleteLoaded: Bool, isInviteSettled: Bool
    ) -> Phase {
      if statsFailed { return .failed }
      guard let stats, isAthleteLoaded else { return .loading }
      return .ready(ParentDayOne.steps(
        schools: stats.schoolCount, coaches: stats.coachCount, events: stats.upcomingEventCount,
        invited: isInviteSettled))
    }
  }

  struct Invite: Equatable {
    let email: String
    let isExpired: Bool
    /// The server only lets whoever sent an invite resend it.
    let canResend: Bool
    var isResending = false
    var outcome: PendingAthleteViewModel.ResendOutcome?
  }

  let phase: Phase
  let athleteFirstName: String?
  var favoriteSchoolName: String?
  var coachSchool: FirstCoachSchool?
  var invite: Invite?
  var athleteSteps: [WhatMattersItem] = []
  var athleteStepsHeading = ""
  var athleteStepsNote = ""
  let onOpen: (ParentDayOne.Step) -> Void
  let onResend: () -> Void
  let onRetry: () -> Void

  private static let resentMessage = String(localized: "Invite sent again.")

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if phase == .loading {
        loadingRows
      } else {
        header
        if case .ready(let steps) = phase {
          ForEach(Array(steps.enumerated()), id: \.element) { index, step in
            row(step, isMain: index == 0, position: index + 1)
          }
        } else {
          failureLine
        }
        if let invite { inviteLine(invite) }
        if !athleteSteps.isEmpty { athleteStepsSection }
      }
    }
    .padding()
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.Surface.card)
    .clipShape(.rect(cornerRadius: 12))
    .brandShadowSm()
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("parent-day-one")
    .onChange(of: invite?.outcome) { _, outcome in
      switch outcome {
      case .sent: AccessibilityNotification.Announcement(Self.resentMessage).post()
      case .failed(let message): AccessibilityNotification.Announcement(message).post()
      case nil: break
      }
    }
  }

  @ViewBuilder
  private var header: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(ParentDayOne.title(athleteFirstName: athleteFirstName))
        .font(.brand(.headline))
        .accessibilityAddTraits(.isHeader)
      Text(ParentDayOne.note(athleteFirstName: athleteFirstName))
        .font(.brand(.subheadline))
        .foregroundStyle(Color.secondaryText)
      if let favoriteSchoolName {
        (Text(FirstRunCopy.pendingTopSchoolLabel) + Text(favoriteSchoolName).fontWeight(.semibold))
          .font(.brand(.subheadline))
          .foregroundStyle(Color.secondaryText)
      }
    }
  }

  @ViewBuilder
  private var loadingRows: some View {
    VStack(spacing: 10) {
      ForEach(0..<3, id: \.self) { index in
        RoundedRectangle(cornerRadius: 10)
          .fill(Color(.secondarySystemBackground))
          .frame(height: index == 0 ? 96 : 56)
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Loading your next steps")
  }

  private func row(_ step: ParentDayOne.Step, isMain: Bool, position: Int) -> some View {
    let item = ParentDayOne.item(step, athleteFirstName: athleteFirstName, coachSchool: coachSchool)
    let isStacked = isMain || dynamicTypeSize.isAccessibilitySize
    let layout = isStacked
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
      : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
    return layout {
      VStack(alignment: .leading, spacing: 4) {
        Text(item.title)
          .font(isMain ? .brand(.headline) : .brand(.subheadline, weight: .medium))
        Text(item.why)
          .font(.brand(.caption))
          .foregroundStyle(Color.secondaryText)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      NextUpActionButton(title: item.action, context: item.title, isMain: isMain, fillsWidth: isStacked) {
        RecordAnalytics.parentDayOneOpened(step, position: position)
        onOpen(step)
      }
    }
    .padding(isMain ? 14 : 12)
    .background(isMain ? Color.accentPrimary.opacity(0.08) : Color(.secondarySystemBackground))
    .clipShape(.rect(cornerRadius: 10))
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("day-one-\(step.rawValue)")
  }

  @ViewBuilder
  private var failureLine: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text("Couldn't load what you've added so far.")
        .font(.brand(.subheadline))
        .foregroundStyle(Color.secondaryText)
      linkButton(String(localized: "Try again"), action: onRetry)
    }
  }

  private func inviteLine(_ invite: Invite) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(invite.isExpired
        ? String(localized: "The invite expired.")
        : String(localized: "Waiting for \(athleteFirstName ?? ParentRestriction.fallbackAthleteName)."))
        .font(.brand(.subheadline, weight: .medium))
      Text("Sent to \(invite.email)")
        .font(.brand(.caption))
        .foregroundStyle(Color.secondaryText)
      if invite.canResend {
        linkButton(
          invite.isResending ? String(localized: "Sending...") : String(localized: "Resend invite"), action: onResend
        )
        .disabled(invite.isResending)
        .accessibilityIdentifier("day-one-resend")
      }
      switch invite.outcome {
      case .sent:
        Text(Self.resentMessage)
          .font(.brand(.caption))
          .foregroundStyle(Color.secondaryText)
      case .failed(let message):
        Text(message)
          .font(.brand(.caption))
          .foregroundStyle(Color.errorRed)
      case nil:
        EmptyView()
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("day-one-waiting")
  }

  @ViewBuilder
  private var athleteStepsSection: some View {
    VStack(alignment: .leading, spacing: 10) {
      Divider()
      Text(athleteStepsHeading)
        .font(.brand(.subheadline, weight: .semibold))
        .accessibilityAddTraits(.isHeader)
      Text(athleteStepsNote)
        .font(.brand(.caption))
        .foregroundStyle(Color.secondaryText)
      ForEach(athleteSteps) { step in
        VStack(alignment: .leading, spacing: 2) {
          Text(step.title)
            .font(.brand(.subheadline, weight: .medium))
          Text(step.whyItMatters)
            .font(.brand(.caption))
            .foregroundStyle(Color.secondaryText)
        }
        .accessibilityElement(children: .combine)
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("pendingAthleteSteps")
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
}
