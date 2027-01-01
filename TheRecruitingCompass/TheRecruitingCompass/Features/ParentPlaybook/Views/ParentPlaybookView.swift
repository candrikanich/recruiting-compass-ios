import SwiftUI

/// Web `pages/help/parent-playbook.vue`.
struct ParentPlaybookView: View {
  @State private var viewModel = ParentPlaybookViewModel()
  @Environment(AuthManager.self) private var authManager
  @Environment(FamilyManager.self) private var familyManager
  @Environment(\.openParentTipDestination) private var openDestination
  @Environment(\.openMoreSection) private var openMoreSection

  private var isParent: Bool {
    ParentPlaybookAccess.isParent(member: familyManager.currentMember, role: authManager.user?.role)
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        if isParent {
          Text("Short ideas for supporting your athlete without taking over.")
            .font(.brand(.subheadline))
            .foregroundStyle(.secondary)
          tipsSwitch
          allTips
        } else {
          Text("This page is for parents and guardians. If that's you, sign in to your parent account to read it.")
            .font(.brand(.body))
        }
      }
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding()
    }
    .background(Color(.systemGroupedBackground))
    .navigationTitle("Parent Playbook")
    .navigationBarTitleDisplayMode(.inline)
    .task(id: isParent) {
      if isParent { await viewModel.load() }
    }
  }

  @ViewBuilder private var tipsSwitch: some View {
    VStack(alignment: .leading, spacing: 8) {
      if let tipsOn = viewModel.tipsOn {
        Toggle(isOn: Binding(get: { tipsOn }, set: { next in save(next) })) {
          switchText
        }
        .disabled(viewModel.isSaving)
        .frame(minHeight: 44)
        .accessibilityIdentifier("parent-tips-switch")
      } else {
        switchText
        if viewModel.settingFailure == nil {
          ProgressView().accessibilityLabel("Loading your tips setting")
        }
      }

      switch viewModel.settingFailure {
      case .load:
        failure(String(localized: "Couldn't load your tips setting."), retryId: "parent-tips-switch-retry") {
          await viewModel.loadSetting()
        }
      case .save:
        errorText(String(localized: "Couldn't save that. Check your connection and try again."))
      case nil:
        EmptyView()
      }
    }
    .padding()
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.Surface.card)
    .clipShape(.rect(cornerRadius: 12))
  }

  @ViewBuilder private var switchText: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("Tips on Home")
        .font(.brand(.headline))
      Text("One tip at a time, and most weeks no more than one new one.")
        .font(.brand(.subheadline))
        .foregroundStyle(.secondary)
    }
  }

  @ViewBuilder private var allTips: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("All tips")
        .font(.brand(.headline))
        .accessibilityAddTraits(.isHeader)

      switch viewModel.tips {
      case .loading:
        ProgressView().accessibilityLabel("Loading tips")
      case .failed:
        failure(
          String(localized: "Couldn't load the tips. Check your connection and try again."),
          retryId: "parent-tips-retry"
        ) {
          await viewModel.loadTips()
        }
      case .loaded(let tips):
        ForEach(tips) { tip in
          row(tip)
          Divider()
        }
        worries
      }
    }
  }

  private func row(_ tip: ParentTip) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(tip.body)
        .font(.brand(.body))
      if let link = tip.link, let destination = tip.destination {
        Button { openDestination(destination) } label: {
          ParentTipLinkLabel(text: link.label)
        }
        .buttonStyle(.plain)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  @ViewBuilder private var worries: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text("Looking for answers about this school year?")
        .font(.brand(.subheadline))
        .foregroundStyle(.secondary)
      Button { openMoreSection(.timeline) } label: {
        ParentTipLinkLabel(text: String(localized: "See common worries in your plan"))
      }
      .buttonStyle(.plain)
    }
  }

  private func save(_ next: Bool) {
    Task {
      await viewModel.setTipsOn(next)
      if viewModel.settingFailure == .save {
        AccessibilityNotification.Announcement(
          String(localized: "Couldn't save that. Check your connection and try again.")
        ).post()
      }
    }
  }

  private func errorText(_ message: String) -> some View {
    Text(message)
      .font(.brand(.subheadline))
      .foregroundStyle(Color.errorRed)
  }

  private func failure(_ message: String, retryId: String, retry: @escaping () async -> Void) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      errorText(message)
      Button { Task { await retry() } } label: {
        ParentTipLinkLabel(text: String(localized: "Try again"))
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier(retryId)
    }
  }
}
