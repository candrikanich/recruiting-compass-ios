import SwiftUI

/// Progress of a press-and-hold confirmation. Pure so the timing rules are testable without a gesture:
/// holding fills at `1 / holdDuration` per second, letting go early drains `drainMultiplier` times faster.
struct HoldProgress: Equatable {
  static let holdDuration: Double = 1.2
  static let drainMultiplier: Double = 3

  private(set) var value: Double = 0
  private(set) var isHolding = false
  private(set) var isComplete = false

  mutating func begin() {
    guard !isComplete else { return }
    isHolding = true
  }

  mutating func release() {
    isHolding = false
  }

  /// Advances by `delta` seconds. Returns true once, on the tick that completes the hold.
  mutating func tick(delta: Double) -> Bool {
    guard !isComplete, delta > 0 else { return false }
    if isHolding {
      value = min(1, value + delta / Self.holdDuration)
      guard value >= 1 else { return false }
      isHolding = false
      isComplete = true
      return true
    }
    value = max(0, value - delta * Self.drainMultiplier / Self.holdDuration)
    return false
  }

  var needsTicks: Bool { isHolding || (value > 0 && !isComplete) }

  mutating func reset() { self = HoldProgress() }
}

/// Destructive action that has to be held, not tapped. The destructive color fills leading to trailing while the
/// finger is down; lifting early drains it and does nothing. VoiceOver and Switch Control cannot hold, so
/// their activate action asks with a confirmation dialog instead.
struct HoldToConfirmButton: View {
  let title: String
  var holdingTitle: String = String(localized: "Keep holding…")
  var completedTitle: String
  var confirmationTitle: String
  var confirmationButtonTitle: String
  var accessibilityHint: String = String(localized: "Press and hold to confirm. Double tap to open a confirmation.")
  let onConfirm: () -> Void

  @Environment(\.sizeCategory) private var sizeCategory
  @State private var progress = HoldProgress()
  @State private var tickTask: Task<Void, Never>?
  @State private var showsDialog = false
  @State private var startCount = 0
  @State private var completionCount = 0

  private var visibleTitle: String {
    if progress.isComplete { return completedTitle }
    return progress.isHolding ? holdingTitle : title
  }

  var body: some View {
    ZStack {
      RoundedRectangle(cornerRadius: 12).fill(Color.Brand.red100)
      fill
      label.foregroundStyle(Color.errorRed)
      label.foregroundStyle(.white).mask(alignment: .leading) { fillShape }
    }
    .frame(maxWidth: .infinity, minHeight: sizeCategory.isAccessibilityCategory ? 56 : 52)
    .clipShape(.rect(cornerRadius: 12))
    .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Color.errorRed, lineWidth: 1.5) }
    .contentShape(.rect(cornerRadius: 12))
    .onLongPressGesture(minimumDuration: 60, maximumDistance: 24, perform: {}, onPressingChanged: pressingChanged)
    .sensoryFeedback(.impact(weight: .light), trigger: startCount)
    .sensoryFeedback(.success, trigger: completionCount)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(title)
    .accessibilityHint(accessibilityHint)
    .accessibilityAddTraits(.isButton)
    .accessibilityAction { showsDialog = true }
    .confirmationDialog(confirmationTitle, isPresented: $showsDialog, titleVisibility: .visible) {
      Button(confirmationButtonTitle, role: .destructive) { onConfirm() }
      Button("Cancel", role: .cancel) {}
    }
    .onDisappear { tickTask?.cancel() }
  }

  @ViewBuilder
  private var label: some View {
    Text(visibleTitle)
      .font(.brand(.callout, weight: .semibold))
      .multilineTextAlignment(.center)
      .padding(.horizontal, 16)
      .padding(.vertical, 8)
      .frame(maxWidth: .infinity)
      .accessibilityHidden(true)
  }

  @ViewBuilder
  private var fill: some View {
    fillShape.accessibilityHidden(true)
  }

  @ViewBuilder
  private var fillShape: some View {
    Rectangle()
      .fill(Color.errorRed)
      .scaleEffect(x: progress.value, anchor: .leading)
  }

  private func pressingChanged(_ isPressing: Bool) {
    if isPressing {
      guard !progress.isComplete, !progress.isHolding else { return }
      progress.begin()
      startCount += 1
      startTicking()
    } else if !progress.isComplete {
      progress.release()
      startTicking()
    }
  }

  /// One loop drives both directions, measuring real elapsed time so a slow frame cannot stretch the hold.
  private func startTicking() {
    tickTask?.cancel()
    tickTask = Task { @MainActor in
      var last = ContinuousClock.now
      while progress.needsTicks, !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(16))
        let now = ContinuousClock.now
        let delta = (now - last) / .seconds(1)
        last = now
        if progress.tick(delta: delta) {
          completionCount += 1
          onConfirm()
          scheduleReset()
        }
      }
    }
  }

  private func scheduleReset() {
    tickTask = Task { @MainActor in
      try? await Task.sleep(for: .seconds(2.2))
      guard !Task.isCancelled else { return }
      progress.reset()
    }
  }
}

#Preview("Hold to confirm") {
  VStack(spacing: 16) {
    HoldToConfirmButton(
      title: "Hold to delete my account",
      completedTitle: "Requested",
      confirmationTitle: "Delete your account?",
      confirmationButtonTitle: "Delete my account",
      onConfirm: {}
    )
  }
  .padding()
}
