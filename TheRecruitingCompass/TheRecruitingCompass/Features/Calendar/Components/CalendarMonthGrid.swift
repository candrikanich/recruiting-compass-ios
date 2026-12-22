import SwiftUI

/// Month grid for Calendar: six Sunday-first weeks, with up to three dots on a day that has something.
struct CalendarMonthGrid: View {
  let title: String
  let days: [CalendarDay]
  let items: [CalendarItem]
  @Binding var selectedDay: String?
  let onChangeMonth: (Int) -> Void

  private static let weekdays = ["S", "M", "T", "W", "T", "F", "S"]
  private static let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        monthButton("chevron.left", label: String(localized: "Previous month"), offset: -1)
        Spacer()
        Text(title)
          .font(.brand(.headline))
          .accessibilityAddTraits(.isHeader)
        Spacer()
        monthButton("chevron.right", label: String(localized: "Next month"), offset: 1)
      }

      LazyVGrid(columns: Self.columns, spacing: 4) {
        ForEach(Array(Self.weekdays.enumerated()), id: \.offset) { _, day in
          Text(day)
            .font(.brand(.caption))
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
        }
        ForEach(days) { day in
          dayCell(day, items: items.on(day: day.date))
        }
      }
    }
  }

  @ViewBuilder
  private func monthButton(_ image: String, label: String, offset: Int) -> some View {
    Button {
      onChangeMonth(offset)
    } label: {
      Image(systemName: image)
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(label)
  }

  @ViewBuilder
  private func dayCell(_ day: CalendarDay, items: [CalendarItem]) -> some View {
    let isSelected = selectedDay == day.date
    Button {
      selectedDay = isSelected ? nil : day.date
    } label: {
      VStack(spacing: 4) {
        Text("\(day.dayNumber)")
          .font(.brand(.subheadline))
          .lineLimit(1)
          .minimumScaleFactor(0.5)
          .foregroundStyle(day.isCurrentMonth ? .primary : .secondary)
        HStack(spacing: 2) {
          ForEach(items.prefix(3)) { item in
            Circle()
              .fill(item.color)
              .frame(width: 5, height: 5)
          }
        }
        .frame(height: 6)
      }
      .frame(maxWidth: .infinity, minHeight: 44)
      .background(isSelected ? Color.accentColor.opacity(0.15) : Color.clear)
      .clipShape(.rect(cornerRadius: 8))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(items.isEmpty)
    .accessibilityLabel(CalendarViewModel.dayTitle(day.date))
    .accessibilityValue(items.isEmpty ? "" : items.count == 1 ? String(localized: "1 item") : String(localized: "\(items.count) items"))
    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
  }
}
