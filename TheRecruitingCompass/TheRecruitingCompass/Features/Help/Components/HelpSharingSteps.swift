import SwiftUI

struct HelpSharingSteps: View {
  var body: some View {
    HelpSectionHeader(title: "Sharing from Safari and other apps")
    Text("Found a camp page, a highlight video or a PDF? Send it to The Recruiting Compass instead of typing it in.")
      .font(.brand(.subheadline))
      .foregroundStyle(.secondary)
    HelpStepCard(
      step: 1, title: "Tap Share",
      bodyText: "In Safari or another app, tap Share, then myCompass. "
        + "Don't see it? Swipe to the end of the row of apps and tap More."
    )
    HelpStepCard(
      step: 2, title: "Check the title and save",
      bodyText: "Camp pages become events, Hudl, YouTube and Vimeo links become video links, and PDFs become documents."
    )
    HelpStepCard(
      step: 3, title: "Review it in the app",
      bodyText: "Go to More → Shared items and tap Review. Nothing is added until you save it there.", isLast: true
    )
    HelpCallout(
      type: .info,
      text: "Camp pages shared from Safari fill in the most. If a page isn't clear about its date, you choose it. "
        + "If a PDF is open in Safari, save it to Files first, then share it from the Files app. "
        + "Shared items stay on this device until you review them, and signing out deletes them."
    )
  }
}
