//
//  TheRecruitingCompassApp.swift
//  TheRecruitingCompass
//
//  Created by Chris Andrikanich on 2/5/26.
//

import LocalAuthentication
import SwiftUI
import Supabase
import UIKit
import UserNotifications
import os
import PostHog

private struct BillingSyncKey: Equatable {
  let userId: String?
  let role: UserRole?
}

struct TheRecruitingCompassApp: App {
  @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
  @State private var authManager = AuthManager.shared
  @State private var familyManager = FamilyManager.shared
  @State private var onboardingManager = OnboardingManager()
  @State private var networkMonitor = NetworkMonitor()
  @State private var nuxProgressManager = NuxProgressManager.shared
  @State private var entitlementStore = EntitlementStore(selectedFamilyUnitId: { FamilyManager.shared.familyUnitId })
  @State private var appUpdateManager = AppUpdateManager()
  @State private var featureFlagStore: FeatureFlagStore
  @State private var billingSession: BillingSession
  @State private var showResetPassword = false
  @State private var pendingResetPasswordFromDeepLink = false
  @State private var pendingInvite: PendingInvite?
  @State private var pendingGuardianClaim: PendingInvite?
  @State private var pendingPushDestination: NotificationDestination?
  @State private var pendingNextUpLink = PendingNextUpLink()
  @Environment(\.accessibilityReduceMotion) var reduceMotion

  init() {
    CrashReporting.start()
    Analytics.setup()
    // RevenueCat stays stopped until a parent signs in (BillingSession): nothing reaches it at launch.
    let launch = BillingSession.launchDependencies(role: { AuthManager.shared.user?.role })
    _featureFlagStore = State(initialValue: launch.flags)
    let flags = launch.flags
    FamilyManager.shared.isBootstrapEmbedEnabled = { flags.isEnabled(.dashboardBootstrapEmbed) }
    _billingSession = State(initialValue: launch.billing)
    BrandFont.configureNavigationBarAppearance()
    if LaunchEnvironment.disablesAnimations(arguments: ProcessInfo.processInfo.arguments) {
      UIView.setAnimationsEnabled(false)
    }
  }

  var body: some Scene {
    WindowGroup {
      Group {
        // Replaces the whole UI rather than overlaying it, so nothing behind it stays reachable —
        // not by VoiceOver, and not by sheets presented from inside the app.
        if case .updateRequired(let version) = appUpdateManager.status {
          UpdateRequiredView(requiredVersion: version)
            .transition(.opacity)
        } else if rootRoute == .checkingSession {
          SessionLoadingView()
        } else if rootRoute == .locked {
          BiometricLockView(authManager: authManager)
        } else if rootRoute == .signedIn {
          AuthenticatedContent(
            authManager: authManager,
            familyManager: familyManager,
            onboardingManager: onboardingManager,
            networkMonitor: networkMonitor,
            pendingPushDestination: $pendingPushDestination,
            pendingNextUp: pendingNextUpBinding
          )
          .task {
            UNUserNotificationCenter.current().delegate = PushNotificationManager.shared
            // Push permission is now requested via PushNotificationPrimingView during
            // onboarding Step 2 (after first school add). For returning users who already
            // granted permission, re-register to keep the device token current.
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            if settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional {
              await PushNotificationManager.shared.requestPermission()
            }
            await PushNotificationManager.shared.syncBadgeCount()
            if let userId = authManager.user?.id {
              try? await PushPreferencesServiceImpl(supabaseManager: .shared).seedDefaultPreferences(userId: userId)
            }
          }
          .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            Task { await PushNotificationManager.shared.syncBadgeCount() }
          }
          .onReceive(NotificationCenter.default.publisher(for: .pushNotificationTapped)) { notification in
            guard let destination = notification.userInfo?["destination"] as? NotificationDestination else {
              pendingPushDestination = nil
              return
            }
            // A cold-launch tap arrives before the first flag refresh; wait for it (fails open on timeout).
            Task {
              await featureFlagStore.waitForInitialState()
              pendingPushDestination = destination.gated(by: featureFlagStore)
            }
          }
        } else {
          NavigationStack {
            LandingView()
          }
        }
      }
      .alert("Update available", isPresented: updatePromptBinding) {
        Button("Update") {
          appUpdateManager.dismissUpdatePrompt()
          UIApplication.shared.open(AppInfo.appStoreURL)
        }
        Button("Not now", role: .cancel) {
          appUpdateManager.dismissUpdatePrompt()
        }
      } message: {
        Text("A new version of The Recruiting Compass is available with the latest improvements and fixes.")
      }
      .animation(
        reduceMotion ? nil : .easeInOut(duration: 0.3),
        value: authManager.isAuthenticated
      )
      .animation(
        reduceMotion ? nil : .easeInOut(duration: 0.2),
        value: authManager.isCheckingSession
      )
      .animation(
        reduceMotion ? nil : .easeInOut(duration: 0.2),
        value: authManager.isLocked
      )
      .overlay {
        if !authManager.isAuthenticated {
          TurnstileChallengeOverlay()
        }
      }
      // The SDK customer must be the signed-in user before any purchase, and detached on sign-out (web#1751).
      // Re-runs when the role loads or the account changes: only a parent is ever sent to the SDK.
      .task(id: BillingSyncKey(userId: authManager.user?.id, role: authManager.user?.role)) {
        await billingSession.sync(userId: authManager.user?.id)
        await billingSession.claimUnacknowledgedPurchases(as: authManager.user?.id)
      }
      .task {
        async let flags: Void = featureFlagStore.refresh()
        await appUpdateManager.check()
        await flags
      }
      .onChange(of: appUpdateManager.isUpdateRequired) { _, isRequired in
        guard isRequired else { return }
        // App-level sheets are presented above the Group, so close them explicitly.
        showResetPassword = false
        pendingInvite = nil
        pendingGuardianClaim = nil
      }
      .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
        Task { await appUpdateManager.checkIfStale() }
        Task { await featureFlagStore.refresh() }
        // A plan can be paid for on another device, or lapse, while the app is in the background.
        if authManager.isAuthenticated { Task { await entitlementStore.refresh() } }
      }
      .alert("Enable \(LABiometryType.current.displayName)?", isPresented: $authManager.pendingBiometricEnrollmentOffer) {
        Button("Enable") {
          do {
            try authManager.enableBiometrics()
          } catch {
            // Keychain write failed — biometrics silently not enabled.
            // User sees the alert dismiss normally.
          }
          authManager.pendingBiometricEnrollmentOffer = false
        }
        Button("Not now", role: .cancel) {
          authManager.pendingBiometricEnrollmentOffer = false
        }
      } message: {
        Text("Sign in quickly and securely with \(LABiometryType.current.displayName) on future visits.")
      }
      .onOpenURL { url in
        handleDeepLink(url)
      }
      .tracksReturnVisits(account: authManager.isAuthenticated ? authManager.user : nil)
      // AuthManager clears the user from several paths (logout, failed session restore,
      // aborted signup), so key off the user id itself rather than any one of them.
      .tracksSharedItemsOwner(
        userId: authManager.user?.id, isCheckingSession: authManager.isCheckingSession,
        deletionRequestedAt: ProfileServiceImpl().getDeletionStatus, reset: resetUserScopedState)
      .onChange(of: featureFlagStore.isEnabled(.shareInbox), initial: true) { _, isEnabled in
        SharedItemStore.shared.setAcceptsItems(isEnabled)
      }
      // The store already reads as "not loaded" for a family it hasn't fetched; this makes it fetch.
      .onChange(of: familyManager.familyUnitId) { _, selected in
        guard authManager.isAuthenticated else { return }
        Task { await entitlementStore.load(familyUnitId: selected) }
      }
      .onChange(of: authManager.isCheckingSession) { _, isChecking in
        if !isChecking { pendingNextUpLink.sessionCheckEnded(isAuthenticated: authManager.isAuthenticated) }
        if !isChecking { UserScopedStateReset.sessionCheckFinished(isAuthenticated: authManager.isAuthenticated) }
        if !isChecking, !authManager.isAuthenticated, pendingResetPasswordFromDeepLink {
          pendingResetPasswordFromDeepLink = false
          showResetPassword = true
        }
      }
      .sheet(
        isPresented: $showResetPassword,
        onDismiss: { pendingResetPasswordFromDeepLink = false },
        content: {
          NavigationStack {
            ResetPasswordView(authManager: authManager)
          }
        }
      )
      .sheet(
        item: onceLaunched($pendingInvite),
        onDismiss: { Task { await familyManager.loadFamilyData() } },
        content: { pending in InviteJoinView(viewModel: InviteJoinViewModel(token: pending.id)) }
      )
      .sheet(
        item: onceLaunched($pendingGuardianClaim),
        onDismiss: { Task { await familyManager.loadFamilyData() } },
        content: { pending in GuardianClaimView(viewModel: GuardianClaimViewModel(token: pending.id)) }
      )
      .environment(authManager)
      .environment(familyManager)
      .environment(networkMonitor)
      .environment(onboardingManager)
      .environment(nuxProgressManager)
      .environment(entitlementStore)
      .environment(appUpdateManager)
      .environment(featureFlagStore)
      .environment(billingSession)
    }
    .commands { GoCommands() }
  }

  private var pendingNextUpBinding: Binding<NextUpDestination?> {
    Binding(
      get: { pendingNextUpLink.ready(isLocked: authManager.isLocked) },
      set: { if $0 == nil { pendingNextUpLink.clear() } }
    )
  }

  private var rootRoute: RootRoute {
    .route(
      isUpdateRequired: appUpdateManager.isUpdateRequired, isCheckingSession: authManager.isCheckingSession,
      isLocked: authManager.isLocked, isAuthenticated: authManager.isAuthenticated)
  }

  /// An invite acts on the signed-in account, so its link waits for the session check and Face ID.
  private func onceLaunched(_ invite: Binding<PendingInvite?>) -> Binding<PendingInvite?> {
    Binding(
      get: { rootRoute == .signedIn || rootRoute == .signedOut ? invite.wrappedValue : nil },
      set: { invite.wrappedValue = $0 }
    )
  }

  private var updatePromptBinding: Binding<Bool> {
    Binding(
      get: { appUpdateManager.isShowingUpdatePrompt },
      set: { isShowing in
        if !isShowing { appUpdateManager.dismissUpdatePrompt() }
      }
    )
  }

  /// App-lifetime state that belongs to one user.
  private func resetUserScopedState() {
    pendingNextUpLink.clear()
    UserScopedStateReset.run(
      familyManager: familyManager,
      nuxProgressManager: nuxProgressManager,
      onboardingManager: onboardingManager,
      entitlementStore: entitlementStore
    )
  }

  private func handleDeepLink(_ url: URL) {
    // A blocked build can't complete invite/reset flows; the link works again after updating.
    guard !appUpdateManager.isUpdateRequired else { return }
    let route = DeepLinkHandler.parse(url)
    switch route {
    case .joinInvite, .guardianClaim:
      // Gated routes wait for the first flag refresh so a cold-launch link can't beat a kill switch.
      Task {
        await featureFlagStore.waitForInitialState()
        guard !appUpdateManager.isUpdateRequired else { return }
        presentRoute(route)
      }
    default:
      presentRoute(route)
    }
  }

  private func presentRoute(_ route: DeepLinkRoute) {
    switch route {
    case .resetPassword:
      pendingResetPasswordFromDeepLink = true
      if !authManager.isCheckingSession, !authManager.isAuthenticated {
        showResetPassword = true
      }
    case .joinInvite(let token):
      guard featureFlagStore.isEnabled(.familyInvites) else { return }
      pendingInvite = PendingInvite(id: token)
    case .guardianClaim(let token):
      guard featureFlagStore.isEnabled(.guardianClaim) else { return }
      pendingGuardianClaim = PendingInvite(id: token)
    case .nextUp(let destination):
      pendingNextUpLink.receive(
        destination, isCheckingSession: authManager.isCheckingSession, isAuthenticated: authManager.isAuthenticated)
    case .unknown:
      break
    }
  }
}

// MARK: - Authenticated Content

private struct AuthenticatedContent: View {
  let authManager: AuthManager
  let familyManager: FamilyManager
  let onboardingManager: OnboardingManager
  let networkMonitor: NetworkMonitor
  @Binding var pendingPushDestination: NotificationDestination?
  @Binding var pendingNextUp: NextUpDestination?
  @Environment(NuxProgressManager.self) private var nuxProgressManager
  @Environment(AppUpdateManager.self) private var appUpdateManager

  /// A foreground inside this window of the last family read skips the re-read; membership changes made in-app
  /// reload explicitly, so only a change made elsewhere can wait for the next foreground after it.
  private static let foregroundFamilyReloadWindow: TimeInterval = 60

  var body: some View {
    ZStack(alignment: .top) {
      switch FamilyGate.route(for: familyManager.membership) {
      case .loading:
        SessionLoadingView()
      case .retry:
        FamilyLoadFailedView(retry: { await loadFamilyAndOnboarding() })
      case .setup:
        FamilySetupView(familyManager: familyManager)
      case .passThrough:
        appContent
      }
    }
    // A parent removed from (or a member of a deleted) family reaches the gate on the next foreground.
    .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
      Task { await familyManager.loadFamilyData(unlessFresherThan: Self.foregroundFamilyReloadWindow) }
    }
    // Joining or creating a family on the gate (or via an invite or claim sheet) must re-evaluate onboarding, or a
    // parent who just joined would land in the wizard instead of the dashboard.
    .onChange(of: familyManager.membership) { old, new in
      // No longer in the family whose steps the widget shows.
      if new == .none { WidgetSnapshotStore.shared.clear() }
      guard FamilyGate.shouldReevaluateOnboarding(from: old, to: new) else { return }
      Task { await onboardingManager.loadStatus(isInFamily: true) }
    }
    .onChange(of: familyManager.selectedAthleteId) { previousId, _ in
      WidgetSnapshotStore.shared.viewedAthleteChanged(from: previousId, isSignedIn: authManager.isAuthenticated)
    }
    // Keyed by user id, not isAuthenticated: resetUserScopedState() puts onboarding back to
    // "loading", so any change of user must reload it or routing would stall.
    .task(id: authManager.user?.id) {
      if authManager.isAuthenticated {
        await loadFamilyAndOnboarding()
        if let userId = authManager.user?.id {
          await nuxProgressManager.load(userId: userId)
        }
      }
    }
  }

  /// Family first: a parent in a family passes onboarding even if the best-effort completion flag is unset.
  private func loadFamilyAndOnboarding() async {
    await familyManager.loadFamilyData()
    await onboardingManager.loadStatus(isInFamily: familyManager.membership == .member)
  }

  // Precedence: full onboarding > sport-only gate > dashboard.
  @ViewBuilder
  private var appContent: some View {
    if onboardingManager.needsOnboarding == true {
      OnboardingWrapperView(onComplete: {
        Task { await familyManager.loadFamilyData() }
      })
    } else if onboardingManager.needsOnboarding == false {
      if onboardingManager.needsSportOnly {
        SportGateView(onComplete: {
          Task { await onboardingManager.loadStatus(isInFamily: familyManager.membership == .member) }
        })
      } else {
        AdaptiveRootView(pendingPushDestination: $pendingPushDestination, pendingNextUp: $pendingNextUp)
          .task { appUpdateManager.evaluateWhatsNew() }
          .sheet(item: whatsNewBinding) { release in
            WhatsNewView(release: release, onDismiss: appUpdateManager.dismissWhatsNew)
          }
        if !networkMonitor.isConnected {
          OfflineBanner()
        }
      }
    } else {
      SessionLoadingView()
    }
  }

  private var whatsNewBinding: Binding<WhatsNewRelease?> {
    Binding(
      get: { appUpdateManager.pendingWhatsNew },
      set: { release in
        if release == nil { appUpdateManager.dismissWhatsNew() }
      }
    )
  }
}

// MARK: - Session Loading (Splash) View

private struct SessionLoadingView: View {
  var body: some View {
    ZStack {
      Color.Brand.forest600
        .ignoresSafeArea()

      CompassLoadingAnimation()
    }
  }
}
