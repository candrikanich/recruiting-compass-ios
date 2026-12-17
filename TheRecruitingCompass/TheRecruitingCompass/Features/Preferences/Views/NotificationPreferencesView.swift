import SwiftUI
import UserNotifications

struct NotificationPreferencesView: View {
  @State private var viewModel: NotificationPreferencesViewModel
  @State private var marketingViewModel: MarketingConsentViewModel
  @Environment(\.openURL) private var openURL
  @Environment(AuthManager.self) private var authManager
  @State private var pushAuthStatus: UNAuthorizationStatus = .notDetermined

  init(
    preferenceService: any PreferenceManaging,
    pushPreferencesService: (any PushPreferencesManaging)? = nil,
    marketingConsentService: (any MarketingConsentManaging)? = nil
  ) {
    _viewModel = State(initialValue: NotificationPreferencesViewModel(
      preferenceService: preferenceService,
      pushPreferencesService: pushPreferencesService
    ))
    _marketingViewModel = State(initialValue: MarketingConsentViewModel(service: marketingConsentService))
  }

  var body: some View {
    Form {
      // In-App Notifications Section
      Section {
        Toggle("Coach follow-up reminders", isOn: $viewModel.settings.enableFollowUpReminders)
          .onChange(of: viewModel.settings.enableFollowUpReminders) { _, _ in
            viewModel.markAsChanged()
          }
          .accessibilityLabel(String(localized: "Enable coach follow-up reminders"))

        if viewModel.settings.enableFollowUpReminders {
          Stepper(
            "Days between reminders: \(viewModel.settings.followUpReminderDays)",
            value: $viewModel.settings.followUpReminderDays,
            in: 1...90
          )
          .onChange(of: viewModel.settings.followUpReminderDays) { _, _ in
            viewModel.markAsChanged()
          }
          .accessibilityLabel(String(localized: "Days between follow-up reminders"))
          .accessibilityValue("\(viewModel.settings.followUpReminderDays) days")
        }

        Toggle("Deadline alerts", isOn: $viewModel.settings.enableDeadlineAlerts)
          .onChange(of: viewModel.settings.enableDeadlineAlerts) { _, _ in
            viewModel.markAsChanged()
          }
          .accessibilityLabel(String(localized: "Enable deadline alerts"))

        Toggle("Daily digest", isOn: $viewModel.settings.enableDailyDigest)
          .onChange(of: viewModel.settings.enableDailyDigest) { _, _ in
            viewModel.markAsChanged()
          }
          .accessibilityLabel(String(localized: "Enable daily digest"))

        Toggle("Inbound contact alerts", isOn: $viewModel.settings.enableInboundInteractionAlerts)
          .onChange(of: viewModel.settings.enableInboundInteractionAlerts) { _, _ in
            viewModel.markAsChanged()
          }
          .accessibilityLabel(String(localized: "Enable inbound contact alerts"))
      } header: {
        Text("In-app notifications")
      }

      // Email Notifications Section
      Section {
        Toggle("Enable email notifications", isOn: $viewModel.settings.enableEmailNotifications)
          .onChange(of: viewModel.settings.enableEmailNotifications) { _, _ in
            viewModel.markAsChanged()
          }
          .accessibilityLabel(String(localized: "Enable email notifications"))

        if viewModel.settings.enableEmailNotifications {
          Toggle("High-priority only", isOn: $viewModel.settings.emailOnlyHighPriority)
            .onChange(of: viewModel.settings.emailOnlyHighPriority) { _, _ in
              viewModel.markAsChanged()
            }
            .accessibilityLabel(String(localized: "Email high-priority notifications only"))
            .padding(.leading, 16)
        }
      } header: {
        Text("Email notifications")
      }

      if marketingViewModel.isEligible {
        MarketingEmailsSection(viewModel: marketingViewModel)
      }

      // Push Notifications Section
      Section {
        if let pushSetupError = viewModel.pushSetupError {
          Label(pushSetupError, systemImage: "exclamationmark.triangle.fill")
            .font(.brand(.subheadline))
            .foregroundStyle(Color.errorRed)
        }
        if pushAuthStatus == .denied {
          HStack {
            Image(systemName: "bell.slash")
              .foregroundStyle(.secondary)
            Text("Push notifications are disabled in iOS Settings.")
              .font(.brand(.subheadline))
              .foregroundStyle(.secondary)
            Spacer()
            Button("Open Settings") {
              if let url = URL(string: UIApplication.openSettingsURLString) {
                openURL(url)
              }
            }
            .font(.brand(.subheadline))
          }
          .accessibilityElement(children: .contain)
        } else {
          ForEach(NotificationType.allCases.filter(\.hasPushPreference), id: \.self) { type in
            Toggle(type.label, isOn: Binding(
              get: { viewModel.pushPreferences[type] ?? true },
              set: { enabled in
                guard let userId = authManager.user?.id else { return }
                Task { await viewModel.updatePushPreference(userId: userId, type: type, enabled: enabled) }
              }
            ))
            .accessibilityLabel(String(localized: "Push notifications for \(type.label)"))
          }
        }
      } header: {
        Text("Push notifications")
      } footer: {
        if pushAuthStatus == .notDetermined {
          Text("Push notifications have not been enabled yet. You'll be prompted when you next use the app.")
            .font(.brand(.caption))
        } else if pushAuthStatus == .authorized || pushAuthStatus == .provisional {
          Text("Controls which notification types trigger a push alert on your device.")
            .font(.brand(.caption))
        }
      }

      // Actions Section
      Section {
        Button("Reset to defaults") {
          Task {
            await viewModel.resetToDefaults()
          }
        }
        .foregroundStyle(Color.errorRed)
        .accessibilityLabel(String(localized: "Reset notification preferences to defaults"))
        .disabled(viewModel.saveStatus == .saving)
      }
    }
    .navigationTitle("Notifications")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .principal) {
        SaveStatusView(status: viewModel.saveStatus)
      }
    }
    .overlay {
      PreferenceLoadingOverlay(
        isLoading: viewModel.isLoading,
        message: String(localized: "Loading preferences...")
      )
    }
    .preferenceErrorAlert(errorMessage: $viewModel.errorMessage)
    .sensoryFeedback(.success, trigger: viewModel.hapticSuccessTrigger)
    .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
      Task {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        pushAuthStatus = settings.authorizationStatus
      }
    }
    .task {
      let settings = await UNUserNotificationCenter.current().notificationSettings()
      pushAuthStatus = settings.authorizationStatus
      await viewModel.loadPreferences()
      if let userId = authManager.user?.id {
        await viewModel.loadPushPreferences(userId: userId)
      }
    }
    .task { await marketingViewModel.load() }
  }
}

/// Marketing consent (web #1066) saves through its own endpoint, independent of the
/// auto-saved notification settings above, and is shown only to marketing-eligible adults.
private struct MarketingEmailsSection: View {
  let viewModel: MarketingConsentViewModel

  var body: some View {
    Section {
      if let errorMessage = viewModel.errorMessage {
        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
          .font(.brand(.subheadline))
          .foregroundStyle(Color.errorRed)
      }
      Toggle("Marketing emails", isOn: Binding(
        get: { viewModel.optIn },
        set: { newValue in Task { await viewModel.setOptIn(newValue) } }
      ))
      .disabled(viewModel.isSaving)
      .accessibilityLabel(String(localized: "Receive marketing emails"))
      .accessibilityIdentifier("marketingEmailsToggle")
    } header: {
      Text("Marketing emails")
    } footer: {
      Text(
        "Recruiting tips, product updates and offers from The Recruiting Compass. You can unsubscribe anytime."
      )
      .font(.brand(.caption))
    }
  }
}

#Preview {
  // Simple preview mock
  final class PreviewMock: PreferenceManaging {
    func fetchPreferences<T: Codable>(category: PreferenceCategory, userId: String?) async throws -> T? {
      return NotificationSettings.default as? T
    }
    func savePreferences<T: Codable>(category: PreferenceCategory, userId: String?, data: T) async throws -> T { data }
    func deletePreferences(category: PreferenceCategory) async throws {}
  }

  return NavigationStack {
    NotificationPreferencesView(preferenceService: PreviewMock())
  }
  .environment(AuthManager.shared)
}
