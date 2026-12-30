import SwiftUI

struct FamilyManagementParentView: View {
  @Bindable var viewModel: FamilyManagementViewModel
  @Environment(FeatureFlagStore.self) private var featureFlags: FeatureFlagStore?

  var body: some View {
    ScrollView {
      VStack(spacing: FamilyConstants.Spacing.large) {
        joinFamilyCard
        if featureFlags.isEnabled(.familyInvites) {
          inviteByEmailCard
        }
        pendingInvitationsSection
        myFamiliesSection
        forwardCoachEmailsSection
      }
      .padding(.horizontal, FamilyConstants.Spacing.medium)
      .padding(.top, FamilyConstants.Spacing.medium)
    }
  }

  // MARK: - Join Family Card
  @ViewBuilder
  private var joinFamilyCard: some View {
    VStack(spacing: FamilyConstants.Spacing.medium) {
      Text("Join a family")
        .font(.brand(.headline))
        .frame(maxWidth: .infinity, alignment: .leading)

      Text("Enter a Family Code shared by an athlete")
        .font(.brand(.subheadline))
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)

      VStack(spacing: FamilyConstants.Spacing.small) {
        TextField("FAM-XXXXXX", text: $viewModel.codeInput)
          .textFieldStyle(.roundedBorder)
          .textInputAutocapitalization(.characters)
          .autocorrectionDisabled(true)
          .font(.system(.body, design: .monospaced))
          .onChange(of: viewModel.codeInput) { _, _ in
            viewModel.formatCodeInput()
          }
          .accessibilityLabel(String(localized: "Enter Family Code"))
          .accessibilityHint("Enter a code like FAM-XXXXXX")

        Button(action: { Task { await viewModel.joinFamily() } }) {
          Group {
            if viewModel.isLoading {
              ProgressView()
                .progressViewStyle(.circular)
                .tint(.white)
            } else {
              Text("Join family")
            }
          }
          .frame(maxWidth: .infinity, minHeight: 44)
          .background(viewModel.isCodeInputValid && !viewModel.isLoading ? Color.accentFill : Color.Brand.slate500)
          .foregroundStyle(.white)
          .clipShape(.rect(cornerRadius: 8))
        }
        .disabled(!viewModel.isCodeInputValid || viewModel.isLoading)
        .accessibilityLabel(String(localized: "Join family button"))
        .accessibilityHint(
          viewModel.isCodeInputValid ? "Join the family using the entered code" : "Enter a valid Family Code to enable"
        )
      }
    }
    .padding(FamilyConstants.Spacing.medium)
    .background(Color.Surface.card)
    .clipShape(.rect(cornerRadius: 12))
    .brandShadowSm()
  }

  // MARK: - Invite by Email Card
  @ViewBuilder
  private var inviteByEmailCard: some View {
    VStack(spacing: FamilyConstants.Spacing.medium) {
      Text(viewModel.inviteCardTitle)
        .font(.brand(.headline))
        .frame(maxWidth: .infinity, alignment: .leading)

      Text(viewModel.parentFamilyHasPlayer
        ? "Parents, step-parents, grandparents, and other relatives get a link to follow the recruiting journey."
        : "They'll receive a link to join your family.")
        .font(.brand(.subheadline))
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)

      Text("Invites expire after 30 days.")
        .font(.brand(.caption))
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)

      if viewModel.offersInviteRoleChoice {
        HStack {
          Text("Role")
            .font(.brand(.subheadline))
            .accessibilityHidden(true)
          Spacer()
          Picker("Role", selection: $viewModel.inviteRole) {
            ForEach(FamilyManagementViewModel.InviteRole.allCases) { role in
              Text(role.label).tag(role)
            }
          }
          .pickerStyle(.menu)
          .accessibilityLabel(String(localized: "Invite role"))
        }
        .frame(minHeight: 44)
      }

      if viewModel.isInvitingAthlete {
        InviteConsentNotice()
      }

      HStack(spacing: FamilyConstants.Spacing.small) {
        TextField(
          "name@example.com",
          text: $viewModel.inviteEmail
        )
          .textFieldStyle(.roundedBorder)
          .keyboardType(.emailAddress)
          .autocapitalization(.none)
          .accessibilityLabel(String(localized: "Family member email address"))

        Button {
          Task { await viewModel.sendEmailInvite() }
        } label: {
          Group {
            if viewModel.isLoading {
              ProgressView().tint(.white)
            } else {
              Text("Send")
            }
          }
          .padding(.horizontal, 12)
          .frame(minWidth: 44, minHeight: 44)
          .background(viewModel.isEmailInviteValid ? Color.accentColor : Color.Brand.slate500)
          .foregroundStyle(.white)
          .clipShape(.rect(cornerRadius: 8))
        }
        .disabled(!viewModel.isEmailInviteValid || viewModel.isLoading)
        .accessibilityLabel(String(localized: "Send invite"))
        .accessibilityHint(viewModel.isEmailInviteValid
          ? "Send email invite to the entered address"
          : "Enter a valid email to enable")
      }
    }
    .padding(FamilyConstants.Spacing.medium)
    .background(Color.Surface.card)
    .clipShape(.rect(cornerRadius: 12))
    .brandShadowSm()
  }

  @ViewBuilder
  private var pendingInvitationsSection: some View {
    if !viewModel.pendingInvitations.isEmpty {
      VStack(spacing: FamilyConstants.Spacing.medium) {
        HStack {
          Text("Pending invitations")
            .font(.brand(.headline))
          Spacer()
          Text("\(viewModel.pendingInvitations.count)")
            .font(.brand(.subheadline))
            .foregroundStyle(.secondary)
        }

        ForEach(viewModel.pendingInvitations) { invite in
          HStack {
            VStack(alignment: .leading, spacing: 4) {
              Text(invite.invitedEmail)
                .font(.brand(.subheadline, weight: .medium))
              Text("Expires \(formattedExpiry(invite.expiresAt ?? ""))")
                .font(.brand(.caption))
                .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Resend") {
              Task { await viewModel.resendInvitation(invite) }
            }
            .buttonStyle(.borderedTapTarget)
            .font(.brand(.caption))
            .accessibilityLabel(String(localized: "Resend invite to \(invite.invitedEmail)"))

            Button("Revoke") {
              Task { await viewModel.revokeInvitation(invite) }
            }
            .buttonStyle(.borderedTapTarget)
            .font(.brand(.caption))
            .foregroundStyle(Color.errorRed)
            .tint(Color.errorRed)
            .accessibilityLabel(String(localized: "Revoke invite to \(invite.invitedEmail)"))
          }
          .padding(.vertical, 4)
        }
      }
      .padding(FamilyConstants.Spacing.medium)
      .background(Color(.systemBackground))
      .clipShape(.rect(cornerRadius: 12))
      .brandShadowSm(cornerRadius: 12)
    }
  }

  private static let expiryFormatter = ISO8601DateFormatter()

  private func formattedExpiry(_ isoString: String) -> String {
    guard let date = Self.expiryFormatter.date(from: isoString) else { return "unknown" }
    return DateFormatter.familyCodeDate.string(from: date)
  }

  // MARK: - My Families Section
  @ViewBuilder
  private var myFamiliesSection: some View {
    VStack(spacing: FamilyConstants.Spacing.medium) {
      HStack {
        Text("My families")
          .font(.brand(.headline))
        Spacer()
        Text("\(viewModel.parentFamilies.count)")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
      }

      if viewModel.isLoading && viewModel.parentFamilies.isEmpty {
        ProgressView()
          .accessibilityLabel(String(localized: "Loading families"))
          .frame(maxWidth: .infinity)
          .padding(.vertical, FamilyConstants.Spacing.extraLarge)
      } else if viewModel.parentFamilies.isEmpty {
        emptyFamiliesState
      } else {
        familiesList
      }
    }
    .padding(FamilyConstants.Spacing.medium)
    .background(Color.Surface.card)
    .clipShape(.rect(cornerRadius: 12))
    .brandShadowSm()
  }

  @ViewBuilder
  private var emptyFamiliesState: some View {
    VStack(spacing: FamilyConstants.Spacing.small) {
      Image(systemName: "person.2.slash")
        .font(.brand(.largeTitle))
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
      Text("No families joined yet")
        .font(.brand(.headline))
      Text("Ask an athlete to share their Family Code")
        .font(.brand(.subheadline))
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
    }
    .padding(.vertical, FamilyConstants.Spacing.extraLarge)
    .frame(maxWidth: .infinity)
  }

  @ViewBuilder
  private var familiesList: some View {
    VStack(spacing: FamilyConstants.Spacing.small) {
      ForEach(viewModel.parentFamilies) { family in
        ParentFamilyCard(
          family: family,
          label: viewModel.displayLabel(for: family),
          onRemoveMember: { viewModel.confirmRemoveMember($0) },
          onLeave: { viewModel.confirmLeave(family) }
        )
      }
    }
  }

  // MARK: - Forward coach emails
  @ViewBuilder
  private var forwardCoachEmailsSection: some View {
    ForEach(viewModel.inboundAddresses) { entry in
      ForwardCoachEmailsCard(
        address: entry.address,
        familyName: viewModel.inboundAddresses.count > 1 ? entry.displayLabel : nil,
        onCopy: { viewModel.copyInboundAddressToClipboard(entry.address) }
      )
    }
  }
}
