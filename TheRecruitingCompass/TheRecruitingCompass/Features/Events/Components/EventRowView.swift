import SwiftUI

struct EventRowView: View {
  let event: FullEvent
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      let badges = dynamicTypeSize.isAccessibilitySize
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
      badges {
        typeBadge
        statusBadge
      }

      Text(event.name)
        .font(.brand(.headline))
        .lineLimit(2)

      Label(formattedDate, systemImage: "calendar")
        .font(.brand(.subheadline))
        .foregroundStyle(.secondary)

      if let time = TimeOfDay.display(event.startTime) {
        Label(time, systemImage: "clock")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
      }

      if let location = locationLine {
        Label(location, systemImage: "mappin")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }

      if let cost = event.cost, cost > 0 {
        Label(cost.formatted(.currency(code: "USD")), systemImage: "dollarsign.circle")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
      }

      if let notes = event.performanceNotes, !notes.isEmpty {
        Text(notes)
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
          .lineLimit(2)
          .padding(.top, 2)
      }
    }
    .padding(.vertical, 4)
  }

  @ViewBuilder
  private var typeBadge: some View {
    let eventType = EventType(rawValue: event.type)
    Text(eventType?.displayName ?? event.type)
      .font(.brand(.caption))
      .fontWeight(.semibold)
      .padding(.horizontal, 8)
      .padding(.vertical, 3)
      .background(typeColor.opacity(0.15))
      .foregroundStyle(typeColor)
      .clipShape(Capsule())
  }

  @ViewBuilder
  private var statusBadge: some View {
    let label = event.attended
      ? String(localized: "Attended")
      : event.registered ? String(localized: "Registered") : String(localized: "Not registered")
    let color: Color = event.attended ? Color.successGreen : event.registered ? Color.accentPrimary : Color.Category.slate
    Text(label)
      .font(.brand(.caption))
      .fontWeight(.semibold)
      .padding(.horizontal, 8)
      .padding(.vertical, 3)
      .background(color.opacity(0.12))
      .foregroundStyle(color)
      .clipShape(Capsule())
  }

  private var typeColor: Color {
    switch EventType(rawValue: event.type) {
    case .showcase: return Color.Category.gold
    case .camp: return .green
    case .officialVisit: return Color.accentPrimary
    case .unofficialVisit: return Color.Category.clay
    case .game: return .orange
    case nil: return Color.Category.slate
    }
  }

  private var formattedDate: String {
    DateFormatting.isoDateRangeString(from: event.startDate, to: event.endDate)
  }

  private var locationLine: String? {
    var parts: [String] = []
    if let city = event.city, !city.isEmpty { parts.append(city) }
    if let state = event.state, !state.isEmpty { parts.append(state) }
    return parts.isEmpty ? nil : parts.joined(separator: ", ")
  }
}
