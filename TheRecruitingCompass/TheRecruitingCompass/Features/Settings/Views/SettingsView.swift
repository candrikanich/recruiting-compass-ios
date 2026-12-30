import SwiftUI

private enum SettingsDestination: Hashable {
  case familyManagement
  case plan
  case profile
  case homeLocation
  case playerDetails
  case schoolPreferences
  case dashboardCustomization
  case notificationPreferences
  case communicationTemplates
  case videoLinks
  case resume
  case inboundDrafts
  case about
}

struct SettingsView: View {
  @Environment(AuthManager.self) private var authManager
  @Environment(FamilyManager.self) private var familyManager
  @Environment(EntitlementStore.self) private var entitlementStore
  @Environment(FeatureFlagStore.self) private var featureFlags: FeatureFlagStore?
  @State private var presentedLegal: LegalDocument?
  @State private var showCodeCopied = false
  @State private var copiedFamilyUnitId: String?
  @State private var viewModel: SettingsViewModel
  @State private var analyticsViewModel: AnalyticsSharingViewModel?

  private let preferenceService: PreferenceManaging

  init(preferenceService: PreferenceManaging = PreferenceServiceImpl(supabaseManager: .shared)) {
    self.preferenceService = preferenceService
    _viewModel = State(initialValue: SettingsViewModel(preferenceService: preferenceService))
  }

  var body: some View {
    List {
        // Plan Section
        Section {
          NavigationLink(value: SettingsDestination.plan) {
            SettingsRow(
              icon: "star.fill",
              title: String(localized: "Plan"),
              description: entitlementStore.hasLoaded
                ? entitlementStore.planLabel(for: authManager.user?.role)
                : String(localized: "Loading…"),
              color: .orange
            )
          }
        } header: {
          Text("Plan")
        }

        // Family Section (code when available + Family management)
        Section {
          if let code = familyManager.familyUnit?.familyCode {
            HStack {
              VStack(alignment: .leading, spacing: 4) {
                Text("Family Code")
                  .font(.brand(.caption))
                  .foregroundStyle(.secondary)
                Text(code)
                  .font(.system(.body, design: .monospaced).weight(.medium))
                  .tracking(1)
              }
              Spacer()
              Button {
                UIPasteboard.general.string = code
                showCodeCopied = true
                Task {
                  try? await Task.sleep(for: .seconds(2))
                  showCodeCopied = false
                }
              } label: {
                Text(showCodeCopied ? String(localized: "Copied!") : String(localized: "Copy"))
                  .font(.brand(.caption, weight: .medium))
              }
              .buttonStyle(.borderedTapTarget)
              .disabled(showCodeCopied)
              .accessibilityLabel(
                showCodeCopied ? String(localized: "Copied to clipboard") : String(localized: "Copy Family Code")
              )
            }
            .padding(.vertical, 4)
          }

          NavigationLink(value: SettingsDestination.familyManagement) {
            SettingsRow(
              icon: "person.3.fill",
              title: String(localized: "Family management"),
              description: String(localized: "Manage family members and share recruiting data"),
              color: Color.errorRed
            )
          }
        } header: {
          Text("Family")
        }

        // Player Info Section
        Section {
          NavigationLink(value: SettingsDestination.homeLocation) {
            SettingsRow(
              icon: "house.fill",
              title: String(localized: "Home location"),
              description: String(localized: "Set your home address to calculate distances to schools"),
              color: Color.accentPrimary,
              badgeStatus: viewModel.homeLocationStatus
            )
          }

          NavigationLink(value: SettingsDestination.playerDetails) {
            SettingsRow(
              icon: "person.fill",
              title: String(localized: "Athlete profile"),
              description: String(localized: "Graduation year, positions, stats, and athletic profile"),
              color: Color.successGreen,
              badgeStatus: viewModel.playerDetailsStatus
            )
          }

          NavigationLink(value: SettingsDestination.videoLinks) {
            SettingsRow(
              icon: "play.rectangle.fill",
              title: String(localized: "Video links"),
              description: String(localized: "Highlight and film links coaches can watch"),
              color: Color.accentPrimary
            )
          }

          NavigationLink(value: SettingsDestination.resume) {
            SettingsRow(
              icon: "doc.richtext.fill",
              title: String(localized: "Resume"),
              description: String(localized: "One page from the profile, to share or save as a PDF"),
              color: Color.successGreen
            )
          }
          .accessibilityIdentifier("settingsResume")
        } header: {
          Text("Athlete info")
        }

        // School Preferences Section
        Section {
          NavigationLink(value: SettingsDestination.schoolPreferences) {
            SettingsRow(
              icon: "target",
              title: String(localized: "School preferences"),
              description: String(localized: "Set criteria for finding your ideal schools"),
              color: Color.Category.gold,
              badgeStatus: viewModel.schoolPreferencesStatus
            )
          }
        } header: {
          Text("School preferences")
        }

        // Dashboard Section
        Section {
          NavigationLink(value: SettingsDestination.dashboardCustomization) {
            SettingsRow(
              icon: "slider.horizontal.3",
              title: String(localized: "Customize Home"),
              description: String(localized: "Choose what shows on Home"),
              color: Color.accentPrimary
            )
          }
        } header: {
          Text("Home screen")
        }

        // Communication & Social Section
        Section {
          NavigationLink(value: SettingsDestination.notificationPreferences) {
            SettingsRow(
              icon: "bell.fill",
              title: String(localized: "Notifications"),
              description: String(localized: "Configure alerts for follow-ups, deadlines, and updates"),
              color: .orange
            )
          }

          NavigationLink(value: SettingsDestination.communicationTemplates) {
            SettingsRow(
              icon: "doc.text.fill",
              title: String(localized: "Communication templates"),
              description: String(localized: "Create and manage email, text, and social media templates"),
              color: .accentPrimary
            )
          }
        } header: {
          Text("Communication & social")
        }

        // Coach Email Forwarding Section — best-effort, non-blocking: web renders nothing
        // while the fetch is pending or fails, so this section only appears once loaded.
        ForEach(featureFlags.isEnabled(.inboundDrafts) ? viewModel.inboundAddresses : []) { entry in
          Section {
            VStack(alignment: .leading, spacing: 8) {
              Text("Forward or CC emails from coaches to this address to automatically draft an interaction log entry for your family.")
                .font(.brand(.caption))
                .foregroundStyle(.secondary)

              HStack {
                Text(entry.address)
                  .font(.system(.body, design: .monospaced).weight(.medium))
                  .lineLimit(1)
                  .truncationMode(.middle)
                Spacer()
                Button {
                  UIPasteboard.general.string = entry.address
                  copiedFamilyUnitId = entry.familyUnitId
                  Task {
                    try? await Task.sleep(for: .seconds(2))
                    if copiedFamilyUnitId == entry.familyUnitId {
                      copiedFamilyUnitId = nil
                    }
                  }
                } label: {
                  Text(copiedFamilyUnitId == entry.familyUnitId ? String(localized: "Copied!") : String(localized: "Copy"))
                    .font(.brand(.caption, weight: .medium))
                }
                .buttonStyle(.borderedTapTarget)
                .disabled(copiedFamilyUnitId == entry.familyUnitId)
                .accessibilityLabel(copiedFamilyUnitId == entry.familyUnitId ? String(localized: "Copied to clipboard") : String(localized: "Copy forwarding address"))
              }
            }
            .padding(.vertical, 4)

            NavigationLink(value: SettingsDestination.inboundDrafts) {
              SettingsRow(
                icon: "tray.and.arrow.down.fill",
                title: String(localized: "Review forwarded emails"),
                description: String(localized: "Confirm or discard drafts created from forwarded emails"),
                color: .accentPrimary
              )
            }
          } header: {
            Text(viewModel.inboundAddresses.count > 1 ? "Forwarded emails — \(entry.displayLabel)" : "Forwarded emails")
          }
        }

        // User Settings Section
        Section {
          NavigationLink(value: SettingsDestination.profile) {
            SettingsRow(
              icon: "person.circle.fill",
              title: String(localized: "User settings"),
              description: String(localized: "Photo, name, email, password, and account settings"),
              color: Color.accentPrimary
            )
          }
        } header: {
          Text("User settings")
        }

        // Privacy Section
        if let analyticsViewModel {
          Section {
            Toggle("Share usage analytics", isOn: Binding(
              get: { analyticsViewModel.isSharing },
              set: { newValue in Task { await analyticsViewModel.setSharing(newValue) } }
            ))
            .disabled(analyticsViewModel.isSaving)
            .accessibilityIdentifier("shareUsageAnalyticsToggle")
            if let message = analyticsViewModel.errorMessage {
              Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.brand(.subheadline))
                .foregroundStyle(Color.errorRed)
            }
          } header: {
            Text("Privacy")
          } footer: {
            Text(AnalyticsSharingViewModel.footer)
          }
        }

        // Legal Section
        Section {
          Button {
            presentedLegal = .termsOfService
          } label: {
            SettingsRow(
              icon: "doc.text",
              title: String(localized: "Terms of Service"),
              description: String(localized: "Read the terms and conditions for using the app"),
              color: .iconGray
            )
          }
          .buttonStyle(.plain)

          Button {
            presentedLegal = .privacyPolicy
          } label: {
            SettingsRow(
              icon: "hand.raised",
              title: String(localized: "Privacy Policy"),
              description: String(localized: "How we collect, use, and protect your data"),
              color: .iconGray
            )
          }
          .buttonStyle(.plain)
        } header: {
          Text("Legal")
        }

        // App Section
        Section {
          NavigationLink(value: SettingsDestination.about) {
            SettingsRow(
              icon: "info.circle.fill",
              title: String(localized: "About & feedback"),
              description: String(localized: "Our mission, and a way to send us feedback or report issues"),
              color: .iconGray
            )
          }
        } header: {
          Text("App")
        }
      }
      .navigationTitle("Settings")
      .navigationBarTitleDisplayMode(.inline)
      .navigationDestination(for: SettingsDestination.self) { destination in
        switch destination {
        case .familyManagement:
          FamilyManagementView()
        case .plan:
          PlanView()
        case .profile:
          ProfileView(preferenceService: preferenceService)
        case .homeLocation:
          HomeLocationView(
            preferenceService: preferenceService,
            targetUserId: familyManager.selectedAthlete?.userId ?? authManager.user?.id
          )
        case .playerDetails:
          PlayerDetailsView(
            preferenceService: preferenceService,
            userRole: authManager.user?.role ?? .player,
            targetUserId: PublicProfileTarget.userId(
              user: authManager.user, selectedAthleteUserId: familyManager.selectedAthlete?.userId)
          )
          .id(familyManager.selectedAthleteId)
        case .schoolPreferences:
          SchoolPreferencesView(
            preferenceService: preferenceService,
            targetUserId: familyManager.selectedAthlete?.userId ?? authManager.user?.id
          )
        case .dashboardCustomization:
          DashboardCustomizationView(preferenceService: preferenceService)
        case .notificationPreferences:
          NotificationPreferencesView(
            preferenceService: preferenceService,
            pushPreferencesService: PushPreferencesServiceImpl(supabaseManager: .shared)
          )
        case .communicationTemplates:
          CommunicationTemplatesView()
        case .videoLinks:
          VideoLinksEditorView(
            athleteUserId: familyManager.selectedAthlete?.userId ?? authManager.user?.id ?? "",
            familyUnitId: familyManager.currentMember?.familyUnitId,
            isReadOnly: false
          )
        case .resume:
          ResumeView(
            athleteId: PublicProfileTarget.userId(
              user: authManager.user, selectedAthleteUserId: familyManager.selectedAthlete?.userId),
            isParent: authManager.user?.role == .parent
          )
          .id(familyManager.selectedAthleteId)
        case .inboundDrafts:
          InboundDraftsView()
        case .about:
          AboutView()
        }
      }
      .task {
        if analyticsViewModel == nil { analyticsViewModel = AnalyticsSharingViewModel(authManager: authManager) }
        await familyManager.loadFamilyData()
        await viewModel.loadCompletionStatus(targetUserId: familyManager.selectedAthlete?.userId)
        await entitlementStore.load(familyUnitId: familyManager.familyUnitId)
        await viewModel.loadInboundAddress()
      }
      .sheet(item: $presentedLegal) { doc in
        doc.view
      }
  }
}

// MARK: - Settings Row Component
private struct SettingsRow: View {
  let icon: String
  let title: String
  let description: String
  let color: Color
  var badgeStatus: SettingsBadgeStatus?

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: icon)
        .font(.brand(.title3))
        .foregroundStyle(.white)
        .frame(width: 36, height: 36)
        .background(color)
        .clipShape(.rect(cornerRadius: 8))
        .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 6) {
          Text(title)
            .font(.brand(.body))
            .fontWeight(.medium)
            .foregroundStyle(.primary)

          if let status = badgeStatus {
            HStack(spacing: 3) {
              Image(systemName: status.iconName)
                .font(.brand(.caption2))
                .accessibilityHidden(true)
              Text(status.label)
            }
            .font(.brand(.caption, weight: .medium))
            .foregroundStyle(status.foregroundColor)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(status.backgroundColor)
            .clipShape(Capsule())
          }
        }

        Text(description)
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
          .lineLimit(2)
      }
    }
    .padding(.vertical, 4)
    .accessibilityElement(children: .combine)
    .accessibilityLabel(
        badgeStatus.map { String(localized: "\(title): \($0.label). \(description)") }
            ?? String(localized: "\(title): \(description)")
    )
  }
}

// MARK: - Preview
#Preview {
  SettingsView()
    .environment(AuthManager.shared)
    .environment(FamilyManager.shared)
    .environment(EntitlementStore())
}
