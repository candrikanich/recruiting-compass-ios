import SwiftUI

struct FamilyManagementPlayerView: View {
  @Bindable var viewModel: FamilyManagementViewModel
  @Environment(FeatureFlagStore.self) private var featureFlags: FeatureFlagStore?

  var body: some View {
    ScrollView {
      VStack(spacing: FamilyConstants.Spacing.large) {
        familyCodeCard
        if featureFlags.isEnabled(.familyInvites) {
          inviteByEmailCard
        }
        pendingInvitationsSection
        familyMembersSection
        forwardCoachEmailsSection
        leaveGuidance
      }
      .padding(.horizontal, FamilyConstants.Spacing.medium)
      .padding(.top, FamilyConstants.Spacing.medium)
    }
    .confirmationDialog(
      "Regenerate Family Code",
      isPresented: $viewModel.showRegenerateConfirmation,
      titleVisibility: .visible
    ) {
      Button("Regenerate", role: .destructive) {
        Task { await viewModel.regenerateCode() }
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("Are you sure? The old code will stop working and anyone trying to join with the old code will not be able to.")
    }
  }

  /// Players own the family and never get a Leave action; the server refuses it too.
  @ViewBuilder
  private var leaveGuidance: some View {
    Text("Athletes can't leave a family. To stop using the app, request account deletion from Profile.")
      .font(.brand(.caption))
      .foregroundStyle(.secondary)
      .frame(maxWidth: .infinity, alignment: .leading)
  }

  // MARK: - Family Code Card
  @ViewBuilder
  private var familyCodeCard: some View {
    VStack(spacing: FamilyConstants.Spacing.medium) {
      Text(viewModel.playerFamilyCodeHeading)
        .font(.brand(.headline))
        .frame(maxWidth: .infinity, alignment: .leading)

      if let code = viewModel.familyCode {
        VStack(spacing: FamilyConstants.Spacing.small) {
          Text(code)
            .font(.system(.largeTitle, design: .monospaced).weight(.bold))
            .tracking(2)
            .frame(maxWidth: .infinity)
            .padding(.vertical, FamilyConstants.Spacing.medium)
            .background(Color.Surface.muted)
            .clipShape(.rect(cornerRadius: 12))
            .accessibilityLabel(String(localized: "\(FamilyUtilities.formatCodeForVoiceOver(code))"))

          if let date = viewModel.formattedCodeGeneratedAt {
            Text("Created \(date)")
              .font(.brand(.caption))
              .foregroundStyle(.secondary)
          }

          VStack(spacing: FamilyConstants.Spacing.small) {
            HStack(spacing: FamilyConstants.Spacing.small) {
              Button(action: { viewModel.copyCodeToClipboard() }) {
                Label("Copy", systemImage: "doc.on.doc")
                  .frame(maxWidth: .infinity)
              }
              .buttonStyle(.bordered)
              .accessibilityLabel(String(localized: "Copy Family Code to clipboard"))

              ShareLink(
                item: "Join my family on The Recruiting Compass with code: \(code)",
                label: {
                  Label("Share", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
                }
              )
              .buttonStyle(.bordered)
              .accessibilityLabel(String(localized: "Share Family Code"))
            }

            Button(action: { viewModel.confirmRegenerateCode() }) {
              Label("Regenerate", systemImage: "arrow.clockwise")
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(Color.errorRed)
            .accessibilityLabel(String(localized: "Regenerate Family Code"))
            .accessibilityHint("Creates a new code and invalidates the old one")
          }
        }
      } else if viewModel.familyCodeUnavailable {
        VStack(spacing: FamilyConstants.Spacing.small) {
          Text("Your Family Code isn't available right now.")
            .font(.brand(.subheadline))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
          Button("Try again") {
            Task { await viewModel.retryMissingFamilyCode() }
          }
          .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, FamilyConstants.Spacing.medium)
      } else {
        ProgressView()
          .accessibilityLabel(String(localized: "Loading Family Code"))
          .frame(maxWidth: .infinity)
          .padding(.vertical, FamilyConstants.Spacing.extraLarge)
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
      Text("Invite parent by email")
        .font(.brand(.headline))
        .frame(maxWidth: .infinity, alignment: .leading)

      Text("They'll receive a link to join your family.")
        .font(.brand(.subheadline))
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)

      Text("Invites expire after 30 days.")
        .font(.brand(.caption))
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)

      HStack(spacing: FamilyConstants.Spacing.small) {
        TextField("parent@example.com", text: $viewModel.inviteEmail)
          .textFieldStyle(.roundedBorder)
          .keyboardType(.emailAddress)
          .textContentType(.emailAddress)
          .autocapitalization(.none)
          .accessibilityLabel(String(localized: "Parent email address"))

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

  // MARK: - Family Members Section
  @ViewBuilder
  private var familyMembersSection: some View {
    VStack(spacing: FamilyConstants.Spacing.medium) {
      HStack {
        Text("Family members")
          .font(.brand(.headline))
        Spacer()
        Text("\(viewModel.familyMembers.count)")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
      }

      if viewModel.loadingMembers {
        ProgressView()
          .accessibilityLabel(String(localized: "Loading family members"))
          .frame(maxWidth: .infinity)
          .padding(.vertical, FamilyConstants.Spacing.extraLarge)
      } else if viewModel.familyMembers.isEmpty {
        emptyMembersState
      } else {
        membersList
      }
    }
    .padding(FamilyConstants.Spacing.medium)
    .background(Color.Surface.card)
    .clipShape(.rect(cornerRadius: 12))
    .brandShadowSm()
  }

  @ViewBuilder
  private var emptyMembersState: some View {
    VStack(spacing: FamilyConstants.Spacing.small) {
      Image(systemName: "person.2.slash")
        .font(.brand(.largeTitle))
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
      Text("No family members yet")
        .font(.brand(.headline))
      Text("Share your Family Code to invite parents")
        .font(.brand(.subheadline))
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
    }
    .padding(.vertical, FamilyConstants.Spacing.extraLarge)
    .frame(maxWidth: .infinity)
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

  @ViewBuilder
  private var membersList: some View {
    VStack(spacing: FamilyConstants.Spacing.small) {
      ForEach(viewModel.familyMembers) { member in
        FamilyMemberCard(
          member: member,
          onRemove: {
            viewModel.confirmRemoveMember(member)
          }
        )
      }
    }
  }

  // MARK: - Helpers
  private func formatCodeForVoiceOver(_ code: String) -> String {
    let parts = code.split(separator: "-")
    guard parts.count == 2 else { return code }
    let prefix = String(parts[0])
    let digits = String(parts[1]).map { String($0) }.joined(separator: " ")
    return "\(prefix) dash \(digits)"
  }

}
