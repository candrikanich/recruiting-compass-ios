import SwiftUI

/// Player details > Inbox: leads from the public profile's Contact and Express-interest forms (web `ProfileInbox.vue`).
struct ProfileInboxView: View {
  @State private var viewModel: ProfileInboxViewModel
  @State private var assigning: ProfileLead?
  private let familyUnitId: String?
  private let userId: String?
  private let inboxService: any ProfileInboxServicing
  private let interactionsService: any InteractionsManaging

  init(
    familyUnitId: String?, userId: String?, inboxService: any ProfileInboxServicing,
    interactionsService: any InteractionsManaging
  ) {
    self.familyUnitId = familyUnitId
    self.userId = userId
    self.inboxService = inboxService
    self.interactionsService = interactionsService
    _viewModel = State(initialValue: ProfileInboxViewModel(service: inboxService))
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        statTiles
        filterPicker
        content
      }
      .padding()
    }
    .task(id: familyUnitId) { await viewModel.load(familyUnitId: familyUnitId) }
    .writeGated(by: viewModel.writeGate)
    .sheet(item: $assigning) { lead in
      AssignCoachSheet(
        viewModel: AssignCoachViewModel(
          lead: lead, familyUnitId: familyUnitId, userId: userId, inboxService: inboxService,
          interactionsService: interactionsService),
        onResolved: { Task { await viewModel.leadAssigned() } })
    }
    .accessibilityIdentifier("profile-inbox")
  }

  @ViewBuilder
  private var statTiles: some View {
    HStack(spacing: 12) {
      StatTile(label: String(localized: "Interest this month"), value: viewModel.counts.interestThisMonth, id: "inbox-stat-interest")
      StatTile(label: String(localized: "Contact this month"), value: viewModel.counts.contactThisMonth, id: "inbox-stat-contact")
    }
  }

  @ViewBuilder
  private var filterPicker: some View {
    Picker("Show", selection: $viewModel.filter) {
      Text("Open").tag(ProfileInboxViewModel.Filter.open)
      Text("All").tag(ProfileInboxViewModel.Filter.all)
    }
    .pickerStyle(.segmented)
    .accessibilityIdentifier("inbox-filter")
  }

  @ViewBuilder
  private var content: some View {
    switch viewModel.state {
    case .loading:
      LoadingStateView(message: String(localized: "Loading your inbox…"))
        .frame(minHeight: 160)
    case .failed:
      VStack(spacing: 4) {
        Text("Couldn't load your inbox").font(.brand(.headline)).accessibilityAddTraits(.isHeader)
        InlineErrorView(message: ProfileInboxViewModel.loadFailedMessage, onRetry: { Task { await viewModel.retry() } })
      }
      .accessibilityIdentifier("inbox-error")
    case .loaded where viewModel.leads.isEmpty:
      EmptyStateView(
        icon: "tray", title: String(localized: "No leads yet"),
        message: String(localized: "Coach interest and messages from your public profile will show up here."))
    case .loaded:
      LazyVStack(alignment: .leading, spacing: 12) {
        Text("We don't verify who sends these. Check that the email matches the school before you reply.")
          .font(.brand(.footnote))
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityIdentifier("inbox-unverified-note")
        ForEach(viewModel.visibleLeads) { lead in
          LeadRow(
            lead: lead, isBusy: viewModel.busyLeadIds.contains(lead.id), error: viewModel.rowErrors[lead.id],
            familyUnitId: familyUnitId,
            onAssign: {
              guard !viewModel.writeGate.blocksWrite() else { return }
              assigning = lead
            },
            onDismiss: { Task { await viewModel.dismiss(lead) } })
        }
      }
    }
  }
}

private struct StatTile: View {
  let label: String
  let value: Int
  let id: String

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("\(value)").font(.brand(.title2, weight: .bold))
      Text(label).font(.brand(.caption)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding()
    .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier(id)
  }
}

private struct LeadRow: View {
  let lead: ProfileLead
  let isBusy: Bool
  let error: String?
  let familyUnitId: String?
  let onAssign: () -> Void
  let onDismiss: () -> Void
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @State private var isNoteExpanded = false

  private var typeText: String {
    lead.type == .interest ? String(localized: "Interest") : String(localized: "Contact")
  }

  private var statusText: String? {
    switch lead.status {
    case .pending: return String(localized: "Needs coach")
    case .resolved: return String(localized: "Tracked")
    case .dismissed: return nil
    }
  }

  private var dateText: String? { LeadDateFormatter.text(for: lead.createdAt) }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      summary
      email
      note
      actions
      if let error {
        Text(error)
          .font(.brand(.caption))
          .foregroundStyle(Color.errorRed)
          .accessibilityIdentifier("inbox-row-error-\(lead.id)")
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding()
    .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
  }

  /// Plain text, not a mail link: replies go through Quick Communication, which holds the guardian lock.
  @ViewBuilder
  private var email: some View {
    Text(lead.replyEmail ?? String(localized: "No email left"))
      .font(.brand(.subheadline))
      .foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)
      .textSelection(.enabled)
      .accessibilityIdentifier("inbox-email-\(lead.id)")
  }

  @ViewBuilder
  private var note: some View {
    if let note = lead.note, !note.isEmpty {
      VStack(alignment: .leading, spacing: 0) {
        Text(note)
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
          .lineLimit(lead.hasLongNote && !isNoteExpanded ? 2 : nil)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityIdentifier("inbox-note-\(lead.id)")
        if lead.hasLongNote {
          Button { isNoteExpanded.toggle() } label: {
            Text(isNoteExpanded ? "Show less" : "Show more")
              .font(.brand(.subheadline, weight: .semibold))
              .frame(minHeight: 44)
              .contentShape(Rectangle())
          }
          .accessibilityLabel(
            isNoteExpanded
              ? String(localized: "Show less of the message from \(lead.coachName)")
              : String(localized: "Show more of the message from \(lead.coachName)"))
          .accessibilityIdentifier("inbox-note-toggle-\(lead.id)")
        }
      }
    }
  }

  /// One VoiceOver element: type, status, coach, title, program and school, date. The email and note are their own
  /// elements so each can be selected or opened.
  @ViewBuilder
  private var summary: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(alignment: .firstTextBaseline) {
        FlowLayout(spacing: 6) {
          BadgeView(text: typeText, color: lead.type == .interest ? .purple : .blue)
          if let statusText {
            BadgeView(text: statusText, color: lead.status == .pending ? .orange : .emerald)
          }
        }
        Spacer(minLength: 8)
        if let dateText {
          Text(dateText).font(.brand(.caption)).foregroundStyle(.secondary).accessibilityIdentifier("inbox-date-\(lead.id)")
        }
      }
      Text(lead.coachName).font(.brand(.headline)).fixedSize(horizontal: false, vertical: true)
      if let details = lead.details {
        Text(details).font(.brand(.subheadline)).foregroundStyle(.secondary)
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(spokenSummary)
    .accessibilityIdentifier("inbox-summary-\(lead.id)")
  }

  /// Type, status, coach, details, date: the order the screen's spec asks VoiceOver to read.
  private var spokenSummary: String {
    [typeText, statusText, lead.coachName, lead.details, dateText]
      .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
  }

  @ViewBuilder
  private var actionButtons: some View {
    Button(action: onAssign) { Text("Assign coach").frame(maxWidth: .infinity, minHeight: 44) }
      .buttonStyle(.borderedProminent)
      .accessibilityLabel(String(localized: "Assign coach for \(lead.coachName)"))
      .accessibilityIdentifier("inbox-assign-\(lead.id)")
    Button(action: onDismiss) { Text("Dismiss").frame(maxWidth: .infinity, minHeight: 44) }
      .buttonStyle(.bordered)
      .accessibilityLabel(String(localized: "Dismiss \(lead.coachName)"))
      .accessibilityIdentifier("inbox-dismiss-\(lead.id)")
    if isBusy { ProgressView() }
  }

  @ViewBuilder
  private var actions: some View {
    if lead.status == .pending {
      Group {
        if dynamicTypeSize.isAccessibilitySize {
          VStack(spacing: 8) { actionButtons }
        } else {
          HStack(spacing: 8) { actionButtons }
        }
      }
      .disabled(isBusy)
    } else if lead.status == .resolved, let interactionId = lead.interactionId, let familyUnitId {
      NavigationLink {
        InteractionDetailView(interactionId: interactionId, familyUnitId: familyUnitId)
      } label: {
        Text("View interaction").font(.brand(.subheadline, weight: .semibold))
      }
      .frame(minHeight: 44, alignment: .leading)
      .accessibilityLabel(String(localized: "View interaction with \(lead.coachName)"))
      .accessibilityIdentifier("inbox-view-interaction-\(lead.id)")
    }
  }
}
