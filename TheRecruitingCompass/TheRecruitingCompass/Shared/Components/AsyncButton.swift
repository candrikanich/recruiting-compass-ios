import SwiftUI

/// Full-width (by default) action button with a loading state, 44pt hit target,
/// VoiceOver labels that swap while busy, and a press scale that respects Reduce Motion.
///
/// Pass `progress` (0...1) while loading to turn the button into a determinate progress track; when the work
/// finishes at 100% it springs back with a checkmark and `successTitle`. Without `progress` the busy state is
/// the same spinner as before, morphed in rather than swapped.
///
/// ViewModels keep owning `isLoading` so form fields can disable in sync. Pass
/// `isDisabled` for validation; the button also disables itself while loading.
struct AsyncButton: View {
  enum Style {
    case primary
    case secondary
    case destructive
  }

  let title: String
  var loadingTitle: String?
  var systemImage: String?
  var style: Style = .primary
  var isLoading: Bool = false
  /// Determinate progress, 0...1. Out-of-range values are clamped; nil means indeterminate.
  var progress: Double?
  /// Shown with a checkmark for a moment after loading ends having reached 100%.
  var successTitle: String?
  var isDisabled: Bool = false
  var expandsHorizontally: Bool = true
  var accessibilityLabelOverride: String?
  var loadingAccessibilityLabel: String?
  var accessibilityHint: String?
  var loadingAccessibilityHint: String?
  let action: () -> Void

  @Environment(\.sizeCategory) private var sizeCategory
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var showsSuccess = false
  @State private var peakProgress: Double?
  @State private var successTask: Task<Void, Never>?

  var clampedProgress: Double? {
    AsyncButtonProgress.clamped(progress)
  }

  /// True while the button is collapsed into its determinate progress track.
  var showsTrack: Bool {
    isLoading && clampedProgress != nil
  }

  var displayTitle: String {
    if showsSuccess, let successTitle {
      return successTitle
    }
    if isLoading, let loadingTitle {
      return loadingTitle
    }
    return title
  }

  var isInteractionDisabled: Bool {
    isLoading || isDisabled
  }

  var accessibilityLabel: String {
    if showsSuccess, let successTitle {
      return successTitle
    }
    if isLoading {
      return loadingAccessibilityLabel ?? displayTitle
    }
    return accessibilityLabelOverride ?? title
  }

  var accessibilityHintText: String {
    if isLoading {
      return loadingAccessibilityHint ?? String(localized: "Please wait")
    }
    return accessibilityHint ?? ""
  }

  /// Spoken after the label, e.g. "Uploading, 40 percent".
  var accessibilityValueText: String {
    guard showsTrack, let clampedProgress else { return "" }
    return String(localized: "\(AsyncButtonProgress.percent(clampedProgress)) percent")
  }

  var body: some View {
    Button(role: style == .destructive ? .destructive : nil, action: performAction) {
      buttonContent
    }
    .buttonStyle(PressScaleButtonStyle(isDimmed: isInteractionDisabled && !showsTrack))
    .disabled(isInteractionDisabled)
    .animation(reduceMotion ? nil : .spring(duration: 0.32, bounce: 0.15), value: showsTrack)
    .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: isLoading)
    .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: showsSuccess)
    .accessibilityLabel(accessibilityLabel)
    .accessibilityValue(accessibilityValueText)
    .accessibilityHint(accessibilityHintText)
    .accessibilityAddTraits(isLoading ? .updatesFrequently : [])
    .onChange(of: progress, initial: true) { _, new in trackPeak(new) }
    .onChange(of: isLoading) { old, loading in loadingChanged(from: old, to: loading) }
    .onDisappear { successTask?.cancel() }
  }

  @ViewBuilder
  private var buttonContent: some View {
    morphingContent
      .frame(
        maxWidth: expandsHorizontally ? .infinity : nil,
        minHeight: showsTrack ? ProgressTrack.height : minHeight
      )
      .padding(.horizontal, expandsHorizontally || showsTrack ? 0 : 16)
      .foregroundStyle(foregroundStyle)
      .background { if !showsTrack { background } }
      .clipShape(.rect(cornerRadius: showsTrack ? ProgressTrack.height / 2 : 8))
  }

  @ViewBuilder
  private var morphingContent: some View {
    if showsTrack, let clampedProgress {
      ProgressTrack(progress: clampedProgress, fill: trackFill)
        .transition(.opacity)
    } else {
      label
        .font(.brand(.callout, weight: .semibold))
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .transition(.opacity)
    }
  }

  private func trackPeak(_ new: Double?) {
    peakProgress = max(peakProgress ?? 0, AsyncButtonProgress.clamped(new) ?? 0)
  }

  private func loadingChanged(from old: Bool, to loading: Bool) {
    if loading {
      successTask?.cancel()
      showsSuccess = false
      peakProgress = AsyncButtonProgress.clamped(progress)
    } else if old, successTitle != nil, AsyncButtonProgress.celebrates(peak: peakProgress) {
      celebrate()
    }
  }

  private var trackFill: Color {
    style == .destructive ? .errorRed : .accentFill
  }

  private func celebrate() {
    showsSuccess = true
    successTask = Task { @MainActor in
      try? await Task.sleep(for: .seconds(1.6))
      guard !Task.isCancelled else { return }
      showsSuccess = false
    }
  }

  private var minHeight: CGFloat {
    sizeCategory.isAccessibilityCategory ? 56 : 48
  }

  @ViewBuilder
  private var label: some View {
    HStack(spacing: 8) {
      if isLoading {
        ProgressView()
          .tint(progressTint)
          .transition(.scale.combined(with: .opacity))
      } else if showsSuccess {
        Image(systemName: "checkmark")
          .accessibilityHidden(true)
          .transition(.scale.combined(with: .opacity))
      } else if let systemImage {
        Image(systemName: systemImage)
          .accessibilityHidden(true)
      }

      Text(displayTitle)
    }
  }

  private var foregroundStyle: Color {
    switch style {
    case .primary:
      return .white
    case .secondary:
      return .primary
    case .destructive:
      return Color(light: Color.Brand.red700, dark: Color.Brand.red400)
    }
  }

  private var progressTint: Color {
    style == .primary ? .white : foregroundStyle
  }

  @ViewBuilder
  private var background: some View {
    switch style {
    case .primary:
      Color.accentFill
    case .secondary:
      Color.Surface.muted
    case .destructive:
      Color.errorBackground
    }
  }

  private func performAction() {
    guard !isInteractionDisabled else { return }
    action()
  }
}

/// Pure rules for the determinate state, kept out of the view so they can be tested directly.
enum AsyncButtonProgress {
  /// Clamps to 0...1; NaN counts as 0 so a bad ratio cannot draw a negative or oversized fill.
  static func clamped(_ progress: Double?) -> Double? {
    guard let progress else { return nil }
    guard !progress.isNaN else { return 0 }
    return min(max(progress, 0), 1)
  }

  static func percent(_ progress: Double) -> Int {
    Int((min(max(progress, 0), 1) * 100).rounded())
  }

  /// A finished load shows the success state only if the work actually reached 100%; a failure that stopped
  /// at 40% goes straight back to the idle title.
  static func celebrates(peak: Double?) -> Bool {
    (peak ?? 0) >= 1
  }
}

private struct ProgressTrack: View {
  static let height: CGFloat = 8
  let progress: Double
  let fill: Color

  var body: some View {
    Capsule()
      .fill(Color.Brand.slate200)
      .overlay(alignment: .leading) {
        Capsule()
          .fill(fill)
          .scaleEffect(x: max(progress, 0.001), anchor: .leading)
          .animation(.linear(duration: 0.12), value: progress)
      }
      .frame(height: Self.height)
      .accessibilityHidden(true)
  }
}

private struct PressScaleButtonStyle: ButtonStyle {
  var isDimmed: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .opacity(isDimmed ? 0.5 : 1)
      .scaleEffect(configuration.isPressed && !reduceMotion && !isDimmed ? 0.96 : 1)
      .animation(
        reduceMotion ? nil : .easeOut(duration: 0.12),
        value: configuration.isPressed
      )
  }
}

#Preview("States") {
  VStack(spacing: 16) {
    AsyncButton(title: "Sign in", loadingTitle: "Signing in...", action: {})
    AsyncButton(title: "Sign in", loadingTitle: "Signing in...", isLoading: true, action: {})
    AsyncButton(title: "Sign in", isDisabled: true, action: {})
    AsyncButton(
      title: "Save draft",
      systemImage: "square.and.arrow.down",
      style: .secondary,
      expandsHorizontally: false,
      action: {}
    )
    AsyncButton(title: "Delete school", style: .destructive, action: {})
  }
  .padding()
}

#Preview("Progress") {
  VStack(spacing: 24) {
    AsyncButton(title: "Upload transcript", loadingTitle: "Uploading", isLoading: true, progress: 0.4, action: {})
    AsyncButton(title: "Upload transcript", loadingTitle: "Uploading", isLoading: true, action: {})
  }
  .padding()
}

#Preview("Dynamic Type xxxl") {
  AsyncButton(
    title: "Create account and connect to this family",
    loadingTitle: "Please wait...",
    action: {}
  )
  .padding()
  .environment(\.sizeCategory, .accessibilityExtraExtraExtraLarge)
}
