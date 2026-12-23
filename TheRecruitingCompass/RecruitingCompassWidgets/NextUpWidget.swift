import SwiftUI
import WidgetKit

struct NextUpWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "NextUp", provider: NextUpProvider()) { entry in
      NextUpWidgetView(state: entry.state)
        .containerBackground(Color.Surface.card, for: .widget)
        .widgetURL(entry.state.link)
    }
    .configurationDisplayName("Next up")
    .description("See your next recruiting step.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

struct NextUpEntry: TimelineEntry {
  let date: Date
  let state: NextUpWidgetState

  /// Stands in for real data in the widget gallery and while the widget loads.
  static var sample: NextUpEntry {
    let step = WidgetSnapshot.Step(
      title: String(localized: "Add your first school"), schoolName: nil,
      why: String(localized: "See how you match with real programs"), action: String(localized: "Add school"),
      link: URL(filePath: "/"))
    return NextUpEntry(
      date: .now, state: .step(step, then: String(localized: "Add your first coach"), viewer: .player))
  }
}

struct NextUpProvider: TimelineProvider {
  func placeholder(in context: Context) -> NextUpEntry { .sample }

  func getSnapshot(in context: Context, completion: @escaping (NextUpEntry) -> Void) {
    completion(context.isPreview ? .sample : entry(WidgetSnapshotStore.shared.load(), at: .now))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<NextUpEntry>) -> Void) {
    let snapshot = WidgetSnapshotStore.shared.load()
    let now = Date.now
    let change = NextUpWidgetState.nextChange(for: snapshot, after: now)
    // Both entries are handed over now, so an old step goes away on time even if iOS delays the next reload.
    let entries = [now, change].compactMap { $0 }.map { entry(snapshot, at: $0) }
    completion(Timeline(entries: entries, policy: change == nil ? .never : .atEnd))
  }

  private func entry(_ snapshot: WidgetSnapshot?, at date: Date) -> NextUpEntry {
    NextUpEntry(date: date, state: NextUpWidgetState(snapshot, now: date))
  }
}

#Preview(as: .systemSmall) {
  NextUpWidget()
} timeline: {
  NextUpEntry.sample
  NextUpEntry(date: .now, state: .caughtUp(viewer: .player))
  NextUpEntry(date: .now, state: .signedOut)
  NextUpEntry(date: .now, state: .needsRefresh(daysOld: 8))
}

#Preview(as: .systemMedium) {
  NextUpWidget()
} timeline: {
  NextUpEntry.sample
  NextUpEntry(date: .now, state: .caughtUp(viewer: .parent(athleteFirstName: "Sam")))
}
