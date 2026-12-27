import SwiftUI

/// Help > Account: what a read-only plan means. Web's `pages/help/account.vue` says the same.
struct HelpReadOnlyPlan: View {
  private let stillWorks = [
    String(localized: "Seeing and exporting everything you've added"),
    String(localized: "Marking tasks complete"),
    String(localized: "Changing your settings and inviting family members"),
    String(localized: "Unpublishing your public profile")
  ]

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HelpSectionHeader(title: String(localized: "When your plan is read-only"))
      paragraph("""
        If a free trial or subscription ends, your family's plan becomes read-only and a message on Home says so. \
        Nothing you added is deleted. This doesn't happen to founding families, who \
        don't need a subscription.
        """)
      Text("What still works").font(.brand(.subheadline, weight: .medium))
      ForEach(stillWorks, id: \.self) { item in
        Label(item, systemImage: "checkmark")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
      }
      paragraph("""
        Adding, editing and deleting schools, coaches, interactions, events, offers, documents and stats are paused \
        until a parent chooses a plan.
        """)
      HelpCallout(
        type: .info,
        text: String(localized: """
          Your public profile is hidden while your plan is read-only. It comes back when a parent chooses a plan.
          """)
      )
    }
  }

  private func paragraph(_ text: LocalizedStringKey) -> some View {
    Text(text)
      .font(.brand(.subheadline))
      .foregroundStyle(.secondary)
  }
}
