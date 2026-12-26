import SwiftUI

struct RecommendationLetterRow: View {
  let letter: RecommendationLetter
  var now: Date = .now

  private var deadline: LetterDeadline { letter.deadline(now: now) }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      VStack(alignment: .leading, spacing: 2) {
        Text(letter.writerName).font(.brand(.headline))
        if let title = letter.writerTitle, !title.isEmpty {
          Text(title).font(.brand(.subheadline)).foregroundStyle(Color.secondaryText)
        }
      }
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 8) { badges }
        VStack(alignment: .leading, spacing: 4) { badges }
      }
      VStack(alignment: .leading, spacing: 4) {
        detail(String(localized: "Requested"), letter.requestedDate.map(LetterDate.display))
        detail(String(localized: "Due"), letter.dueDate.map(LetterDate.display))
        detail(String(localized: "Received"), letter.receivedDate.map(LetterDate.display))
        detail(String(localized: "Email"), letter.writerEmail)
        detail(String(localized: "Notes"), letter.notes)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.vertical, 4)
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
  }

  @ViewBuilder
  private var badges: some View {
    BadgeView(text: letter.status.displayName, color: letter.status.badgeColor)
    if deadline != .ok {
      BadgeView(text: deadline.displayName, color: deadline == .overdue ? .red : .orange)
    }
  }

  @ViewBuilder
  private func detail(_ label: String, _ value: String?) -> some View {
    if let value, !value.isEmpty {
      Text("\(Text(label).foregroundStyle(Color.secondaryText))  \(value)")
        .font(.brand(.subheadline))
    }
  }
}
