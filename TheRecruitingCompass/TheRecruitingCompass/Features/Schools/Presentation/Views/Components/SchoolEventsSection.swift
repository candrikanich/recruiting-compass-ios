import SwiftUI

/// Camps and other events linked to this school. Mirrors web `SchoolEventsCard.vue`.
struct SchoolEventsSection: View {
  @State private var viewModel: SchoolEventsViewModel
  @State private var isAdding = false
  @Environment(FamilyManager.self) private var familyManager

  init(schoolId: String) {
    self.init(viewModel: SchoolEventsViewModel(schoolId: schoolId))
  }

  init(viewModel: SchoolEventsViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Label("Camps and events", systemImage: "calendar")
          .font(.brand(.headline))
          .accessibilityAddTraits(.isHeader)
        Spacer()
        if userId != nil, familyManager.familyUnitId != nil {
          Button { isAdding = true } label: {
            Label("Add an event", systemImage: "plus")
              .labelStyle(.iconOnly)
              .frame(minWidth: 44, minHeight: 44)
              .contentShape(Rectangle())
          }
          .accessibilityIdentifier("schoolAddEvent")
        }
      }
      content
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding()
    .background(Color.Surface.card)
    .clipShape(.rect(cornerRadius: 12))
    .brandShadowMd()
    // Runs again on the way back from an event, which may have changed.
    .task { await viewModel.load() }
    .sheet(isPresented: $isAdding) {
      if let userId, let familyUnitId = familyManager.familyUnitId {
        NavigationStack {
          CreateEventView(eventsService: EventsServiceImpl(), userId: userId, familyUnitId: familyUnitId) { _ in
            isAdding = false
            Task { await viewModel.load() }
          }
        }
      }
    }
  }

  private var userId: String? { familyManager.selectedAthlete?.userId ?? AuthManager.shared.user?.id }

  @ViewBuilder
  private var content: some View {
    if viewModel.loadFailed {
      Text("Couldn't load this school's events.")
        .font(.brand(.subheadline))
        .foregroundStyle(Color.errorRed)
      Button("Try again") { Task { await viewModel.load() } }.frame(minHeight: 44)
    } else if let items = viewModel.items {
      if items.isEmpty {
        Text("""
          Nothing linked to this school yet. Pick the school when you add a camp, showcase or tournament, \
          and it shows up here.
          """)
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
      }
      ForEach(items) { item in
        NavigationLink { EventDetailView(eventId: item.id) } label: { row(item) }
          .buttonStyle(.plain)
          .accessibilityIdentifier("schoolEvent-\(item.id)")
      }
    } else {
      ProgressView().frame(maxWidth: .infinity).accessibilityLabel("Loading events")
    }
  }

  private func row(_ item: SchoolEventsViewModel.Item) -> some View {
    HStack {
      VStack(alignment: .leading, spacing: 2) {
        Text(verbatim: item.event.name)
          .font(.brand(.body, weight: .medium))
        Text(verbatim: summary(item.event))
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
        if let note = item.attendanceNote {
          Text(note)
            .font(.brand(.caption))
            .foregroundStyle(.secondary)
        }
      }
      Spacer()
      Image(systemName: "chevron.right")
        .font(.brand(.caption))
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
    }
    .frame(minHeight: 44)
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
  }

  private func summary(_ event: FullEvent) -> String {
    [
      EventType(rawValue: event.type)?.displayName ?? event.type,
      DateFormatting.isoDateRangeString(from: event.startDate, to: event.endDate),
      [event.city, event.state].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "),
      event.status().label
    ].filter { !$0.isEmpty }.joined(separator: " · ")
  }
}
