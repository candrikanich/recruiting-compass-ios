import SwiftUI

/// Web `ParentTipCard.vue`: one tip, its link, the way to the Playbook and a dismiss button.
struct ParentTipCard: View {
  static var dismissFailedText: String { String(localized: "Couldn't dismiss that tip. Please try again.") }

  let tip: ParentTip
  var dismissFailed = false
  let onOpenLink: (ParentTipDestination) -> Void
  let onDismiss: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .top) {
        Text("Parent Playbook")
          .font(.brand(.headline))
          .accessibilityAddTraits(.isHeader)
        Spacer(minLength: 8)
        Button(action: onDismiss) {
          Image(systemName: "xmark")
            .font(.brand(.subheadline, weight: .semibold))
            .foregroundStyle(Color.secondaryText)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Dismiss tip")
        .accessibilityIdentifier("parent-tip-dismiss")
        .padding(.top, -12)
        .padding(.trailing, -12)
      }

      Text(tip.body)
        .font(.brand(.body))
        .fixedSize(horizontal: false, vertical: true)

      if let link = tip.link, let destination = tip.destination {
        Button { onOpenLink(destination) } label: {
          ParentTipLinkLabel(text: link.label)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("parent-tip-link")
      }

      NavigationLink(value: MorePath.parentPlaybook) {
        ParentTipLinkLabel(text: String(localized: "See all tips"))
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("parent-tip-all")

      if dismissFailed {
        Text(Self.dismissFailedText)
          .font(.brand(.caption))
          .foregroundStyle(Color.errorRed)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .padding()
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.Surface.card)
    .clipShape(.rect(cornerRadius: 12))
    .brandShadowSm()
    .accessibilityElement(children: .contain)
    .accessibilityLabel("Parent Playbook")
    .accessibilityIdentifier("parent-tip")
  }
}

struct ParentTipLinkLabel: View {
  let text: String

  var body: some View {
    Text(text)
      .font(.brand(.subheadline, weight: .medium))
      .foregroundStyle(Color.accentPrimary)
      .multilineTextAlignment(.leading)
      .frame(minWidth: 44, minHeight: 44, alignment: .leading)
      .contentShape(Rectangle())
  }
}

/// The card wired to its view model; nothing when there is no tip.
struct ParentTipSection: View {
  let viewModel: ParentTipViewModel

  @Environment(\.openParentTipDestination) private var openDestination

  var body: some View {
    if let tip = viewModel.tip {
      ParentTipCard(
        tip: tip,
        dismissFailed: viewModel.dismissFailed,
        onOpenLink: { destination in
          viewModel.linkOpened()
          openDestination(destination)
        },
        onDismiss: {
          Task {
            await viewModel.dismiss()
            AccessibilityNotification.Announcement(
              viewModel.dismissFailed ? ParentTipCard.dismissFailedText : String(localized: "Tip dismissed")
            ).post()
          }
        }
      )
    }
  }
}

private struct LoadsParentTip: ViewModifier {
  let viewModel: ParentTipViewModel

  @Environment(FamilyManager.self) private var familyManager
  @Environment(\.scenePhase) private var scenePhase

  func body(content: Content) -> some View {
    let athleteId = ParentPlaybookAccess.athleteId(
      member: familyManager.currentMember, selectedAthlete: familyManager.selectedAthlete)
    content
      // Runs again each time the screen reappears, so tips turned off in the Playbook leave Home.
      .task(id: athleteId) { await viewModel.show(athleteId: athleteId) }
      .onChange(of: scenePhase) { _, phase in
        if phase == .active { Task { await viewModel.reload() } }
      }
  }
}

extension View {
  /// On the screen rather than the card, which is absent until there is a tip.
  func loadsParentTip(_ viewModel: ParentTipViewModel) -> some View {
    modifier(LoadsParentTip(viewModel: viewModel))
  }
}
