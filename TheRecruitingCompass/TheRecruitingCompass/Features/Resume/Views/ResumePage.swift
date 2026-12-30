import SwiftUI

/// The sheet of paper: what the preview shows and the PDF prints, so they can't differ.
/// Fixed sizes and colors on purpose. It's a printed page, not a screen.
struct ResumePage: View {
  /// US Letter, in points.
  static let size = CGSize(width: 612, height: 792)

  let resume: Resume
  let textSize: CGFloat

  private static let ink = Color(red: 0.06, green: 0.09, blue: 0.16)
  private static let secondaryInk = Color(red: 0.28, green: 0.33, blue: 0.41)

  var body: some View {
    VStack(alignment: .leading, spacing: textSize * 1.1) {
      VStack(alignment: .leading, spacing: textSize * 0.2) {
        if !resume.name.isEmpty {
          Text(verbatim: resume.name)
            .font(.system(size: textSize * 2, weight: .bold))
            .accessibilityAddTraits(.isHeader)
        }
        if !resume.headline.isEmpty {
          Text(verbatim: resume.headline).font(.system(size: textSize * 1.1, weight: .semibold))
        }
        if !resume.teams.isEmpty {
          Text(verbatim: resume.teams).foregroundStyle(Self.secondaryInk)
        }
      }
      ForEach(resume.sections, content: section)
    }
    .font(.system(size: textSize))
    .foregroundStyle(Self.ink)
    .fixedSize(horizontal: false, vertical: true)
    .padding(36)
    .frame(width: Self.size.width, alignment: .leading)
    .background(Color.white)
    .environment(\.colorScheme, .light)
  }

  private func section(_ section: Resume.Section) -> some View {
    VStack(alignment: .leading, spacing: textSize * 0.4) {
      Text(verbatim: section.title)
        .font(.system(size: textSize * 1.05, weight: .bold))
        .accessibilityAddTraits(.isHeader)
      Rectangle().fill(Self.secondaryInk.opacity(0.35)).frame(height: 1).accessibilityHidden(true)
      ForEach(Array(section.rows.enumerated()), id: \.offset) { _, row in
        line(row).frame(maxWidth: .infinity, alignment: .leading)
      }
    }
  }

  private func line(_ row: Resume.Row) -> Text {
    guard let detail = row.detail else { return Text(verbatim: row.text) }
    return Text(verbatim: row.text) + Text(verbatim: " · \(detail)").foregroundColor(Self.secondaryInk)
  }
}
