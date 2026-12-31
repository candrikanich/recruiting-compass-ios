import SwiftUI

/// A camp or showcase step on Calendar. Opens its event, where the athlete checks it off.
struct CalendarStepRow: View {
  let item: CalendarStep
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  private var details: String {
    let due = DateFormatting.isoDateString(item.step.dueOn)
    guard let sendBy = item.step.sendBy else { return String(localized: "Event step \u{2022} \(due)") }
    return String(localized: "Event step \u{2022} \(due) \u{2022} Send by \(DateFormatting.isoDateString(sendBy))")
  }

  var body: some View {
    let layout = dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
    layout {
      Image(systemName: "checklist")
        .font(.brand(.body))
        .foregroundStyle(.white)
        .frame(width: 28, height: 28)
        .background(Color.Category.slate)
        .clipShape(Circle())
        .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: 2) {
        Text(verbatim: item.step.title)
          .font(.brand(.body, weight: .medium))
        Text("For \(item.event.name)")
          .font(.brand(.subheadline))
        Text(details)
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(.vertical, 4)
    .accessibilityElement(children: .combine)
  }
}
