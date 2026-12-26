import SwiftUI

/// Wires a screen's `WriteGate` to the app's entitlement store and presents the notice with a way to the Plan screen.
private struct WriteGatedModifier: ViewModifier {
  // Optional so a screen shown without the store (previews, sample-data screens) fails open instead of crashing.
  @Environment(EntitlementStore.self) private var entitlementStore: EntitlementStore?
  @Environment(AuthManager.self) private var authManager: AuthManager?
  @Environment(\.dismiss) private var dismiss
  @Bindable var gate: WriteGate
  /// For a screen that is only a form: the notice comes up as it opens, and the form closes with it.
  let closesScreen: Bool
  @State private var isShowingPlan = false
  @State private var hasAppeared = false
  @State private var wasBlockedOnOpening = false

  func body(content: Content) -> some View {
    content.background { noticeHost }
  }

  /// Hosted on its own invisible view so its alert and sheet never compete with the screen's existing ones.
  @ViewBuilder
  private var noticeHost: some View {
    Color.clear
      .allowsHitTesting(false)
      .accessibilityHidden(true)
      .onAppear {
        if let entitlementStore, let authManager {
          gate.attach(to: entitlementStore, role: { [authManager] in authManager.user?.role })
        }
        guard closesScreen, !hasAppeared else { return }
        hasAppeared = true
        wasBlockedOnOpening = gate.blocksWrite()
      }
      .alert(WriteGate.noticeTitle, isPresented: $gate.isShowingNotice) {
        if gate.offersPlan {
          Button(WriteGate.viewPlanButton) { isShowingPlan = true }
        }
        Button(WriteGate.closeButton, role: .cancel) { closeIfStillBlocked() }
      } message: {
        Text(gate.noticeMessage)
      }
      .sheet(isPresented: $isShowingPlan, onDismiss: closeIfStillBlocked) {
        NavigationStack {
          PlanView()
            .toolbar {
              ToolbarItem(placement: .confirmationAction) {
                Button("Done") { isShowingPlan = false }
              }
            }
        }
      }
  }

  /// Only a form that was blocked as it opened closes: one with something typed in it stays, so nothing is lost.
  private func closeIfStillBlocked() {
    guard wasBlockedOnOpening else { return }
    if gate.isReadOnly() { dismiss() } else { wasBlockedOnOpening = false }
  }
}

extension View {
  func writeGated(by gate: WriteGate, closesScreen: Bool = false) -> some View {
    modifier(WriteGatedModifier(gate: gate, closesScreen: closesScreen))
  }
}
