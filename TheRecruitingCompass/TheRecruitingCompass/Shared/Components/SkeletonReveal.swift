import SwiftUI

/// Soft-edged leading-to-trailing wipe. `progress` 0 hides everything, 1 shows everything; the edge is
/// `band` wide so the reveal reads as a sweep, not a curtain. `reveals: false` is the exact inverse, for the
/// skeleton that masks out while the content masks in.
struct SweepMask: ViewModifier, Animatable {
  static let band: Double = 0.2

  var progress: Double
  var reveals: Bool

  var animatableData: Double {
    get { progress }
    set { progress = newValue }
  }

  /// Gradient stops for a given progress. Locations are clamped to 0...1 and never decrease.
  static func stops(progress: Double, reveals: Bool) -> [Gradient.Stop] {
    let edge = min(max(progress, 0), 1) * (1 + band)
    let solidUntil = min(max(edge - band, 0), 1)
    let clearFrom = min(max(edge, 0), 1)
    let shown: Color = reveals ? .black : .clear
    let hidden: Color = reveals ? .clear : .black
    return [
      .init(color: shown, location: 0),
      .init(color: shown, location: solidUntil),
      .init(color: hidden, location: clearFrom),
      .init(color: hidden, location: 1)
    ]
  }

  func body(content: Content) -> some View {
    content.mask(
      LinearGradient(
        stops: Self.stops(progress: progress, reveals: reveals),
        startPoint: .leading,
        endPoint: .trailing
      )
    )
  }
}

/// Where a `SkeletonReveal` is in its hand-off.
enum RevealPhase: Equatable {
  case loading
  case revealing
  case done

  /// What a change of `isLoading` does to the phase.
  static func next(after phase: RevealPhase, isLoading: Bool) -> RevealPhase {
    switch (phase, isLoading) {
    case (_, true): .loading
    case (.loading, false): .revealing
    case (let other, false): other
    }
  }
}

/// Shows `skeleton` while `isLoading`, then sweeps the real `content` in from the leading edge as the skeleton
/// sweeps out (~0.8 s). `content` is not built while loading, so empty states cannot flash before data arrives.
/// With Reduce Motion on, the two crossfade instead.
struct SkeletonReveal<Skeleton: View, Content: View>: View {
  static var sweepDuration: Double { 0.8 }

  let isLoading: Bool
  @ViewBuilder var skeleton: () -> Skeleton
  @ViewBuilder var content: () -> Content

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var phase: RevealPhase
  @State private var sweep: Double = 0
  @State private var finishTask: Task<Void, Never>?

  init(
    isLoading: Bool,
    @ViewBuilder skeleton: @escaping () -> Skeleton,
    @ViewBuilder content: @escaping () -> Content
  ) {
    self.isLoading = isLoading
    self.skeleton = skeleton
    self.content = content
    _phase = State(initialValue: isLoading ? .loading : .done)
  }

  var body: some View {
    ZStack {
      if phase != .loading {
        content()
          .modifier(SweepMask(progress: contentProgress, reveals: true))
          .opacity(crossfade ? sweep : 1)
      }
      if phase != .done {
        skeleton()
          .modifier(SweepMask(progress: reduceMotion ? 0 : sweep, reveals: false))
          .opacity(crossfade ? 1 - sweep : 1)
          .allowsHitTesting(phase == .loading)
          .accessibilityHidden(phase == .revealing)
      }
    }
    .onChange(of: isLoading) { _, loading in
      finishTask?.cancel()
      let next = RevealPhase.next(after: phase, isLoading: loading)
      guard next == .revealing else {
        sweep = 0
        phase = next
        return
      }
      reveal()
    }
    .onDisappear { finishTask?.cancel() }
  }

  private var crossfade: Bool { reduceMotion && phase == .revealing }

  private var contentProgress: Double {
    phase == .done || reduceMotion ? 1 : sweep
  }

  private func reveal() {
    sweep = 0
    phase = .revealing
    let duration = reduceMotion ? 0.25 : Self.sweepDuration
    withAnimation(reduceMotion ? .easeInOut(duration: duration) : .timingCurve(0.4, 0, 0.2, 1, duration: duration)) {
      sweep = 1
    }
    finishTask = Task { @MainActor in
      try? await Task.sleep(for: .seconds(duration))
      guard !Task.isCancelled else { return }
      phase = .done
    }
  }
}
