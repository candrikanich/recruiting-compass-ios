import SwiftUI

/// The first school and the first coach, the two steps everything else in the app builds on.
struct HelpFirstSteps: View {
  var body: some View {
    HelpSectionHeader(title: "Your first school")
    paragraph(FirstRunCopy.helpFirstSchool)
    HelpSectionHeader(title: "Your first coach")
    paragraph(FirstRunCopy.helpFirstCoach)
  }

  private func paragraph(_ text: String) -> some View {
    Text(text)
      .font(.brand(.subheadline))
      .foregroundStyle(.secondary)
  }
}
