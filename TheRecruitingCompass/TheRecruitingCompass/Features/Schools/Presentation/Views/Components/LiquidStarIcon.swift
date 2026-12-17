import SwiftUI

/// Decisions behind the liquid star, kept separate from the view so Reduce Motion handling is unit-testable.
enum LiquidStarMotion {
  /// How full the star is: 1 when favorited, 0 when not.
  static func fillLevel(isFavorite: Bool) -> Double {
    isFavorite ? 1 : 0
  }

  /// Rises with a springy overshoot; drains with an ease-in. Instant under Reduce Motion.
  static func fillAnimation(toFavorite: Bool, reduceMotion: Bool) -> Animation? {
    guard !reduceMotion else { return nil }
    return toFavorite
      ? .timingCurve(0.34, 1.4, 0.64, 1, duration: 0.9)
      : .timingCurve(0.5, 0, 0.75, 0, duration: 0.45)
  }

  /// The surface wave and the slosh only play while filling, never on drain or under Reduce Motion.
  static func playsFillFlourish(nowFavorite: Bool, reduceMotion: Bool) -> Bool {
    nowFavorite && !reduceMotion
  }

  /// The icon scales with Dynamic Type but must stay inside its fixed 44pt tap target.
  static let maxIconSize: CGFloat = 36

  static func iconSize(scaled: CGFloat) -> CGFloat {
    min(scaled, maxIconSize)
  }

  static let flourishDuration: Duration = .seconds(1.3)
  static let waveDuration: TimeInterval = 1.1
  /// Damped slosh in degrees, evenly spaced across `flourishDuration`.
  static let sloshAngles: [Double] = [14, -9, 5, -2, 0]
}

/// A favorite star that fills like a glass of liquid. Decorative: the owning button carries the accessibility traits.
struct LiquidStarIcon: View {
  let isFavorite: Bool

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @ScaledMetric(relativeTo: .body) private var scaledSize: CGFloat = 24
  private var size: CGFloat { LiquidStarMotion.iconSize(scaled: scaledSize) }
  @State private var flourishCount = 0
  @State private var isWaving = false

  var body: some View {
    ZStack {
      liquid
        .clipShape(StarShape())
      StarShape()
        .stroke(Color.Category.gold, style: StrokeStyle(lineWidth: size / 24, lineJoin: .round))
    }
    .frame(width: size, height: size)
    .animation(
      LiquidStarMotion.fillAnimation(toFavorite: isFavorite, reduceMotion: reduceMotion),
      value: isFavorite
    )
    .onChange(of: isFavorite) { _, nowFavorite in
      if LiquidStarMotion.playsFillFlourish(nowFavorite: nowFavorite, reduceMotion: reduceMotion) {
        flourishCount += 1
      }
    }
    .task(id: flourishCount) {
      guard flourishCount > 0 else { return }
      isWaving = true
      defer { isWaving = false }
      try? await Task.sleep(for: LiquidStarMotion.flourishDuration)
    }
    .accessibilityHidden(true)
  }

  /// The wave clock only ticks while waving, so a settled star costs no per-frame work.
  @ViewBuilder
  private var liquid: some View {
    TimelineView(.animation(paused: !isWaving)) { timeline in
      let cycle = timeline.date.timeIntervalSinceReferenceDate / LiquidStarMotion.waveDuration
      LiquidSurface(level: LiquidStarMotion.fillLevel(isFavorite: isFavorite), wavePhase: cycle.truncatingRemainder(dividingBy: 1))
        .fill(Color.Brand.gold400)
        .keyframeAnimator(initialValue: 0.0, trigger: flourishCount) { content, angle in
          content.rotationEffect(.degrees(angle))
        } keyframes: { _ in
          KeyframeTrack {
            for angle in LiquidStarMotion.sloshAngles {
              CubicKeyframe(angle, duration: 0.26)
            }
          }
        }
    }
  }
}

/// Five-point star in a 48 x 48 design space, matching the web icon.
struct StarShape: Shape {
  private static let points: [CGPoint] = [
    (24, 3), (30.2, 16.5), (45, 18.2), (34, 28.3), (37, 43), (24, 35.6), (11, 43), (14, 28.3), (3, 18.2), (17.8, 16.5)
  ].map { CGPoint(x: $0.0, y: $0.1) }

  func path(in rect: CGRect) -> Path {
    let scale = min(rect.width, rect.height) / 48
    var path = Path()
    path.addLines(Self.points.map { CGPoint(x: rect.minX + $0.x * scale, y: rect.minY + $0.y * scale) })
    path.closeSubpath()
    return path
  }
}

/// Liquid body in the same 48 x 48 space, wider than the star so rotating it never exposes an edge.
/// `level` animates (it may overshoot 1); `wavePhase` is driven per frame and never animated.
struct LiquidSurface: Shape {
  var level: Double
  var wavePhase: Double

  var animatableData: Double {
    get { level }
    set { level = newValue }
  }

  func path(in rect: CGRect) -> Path {
    let scale = min(rect.width, rect.height) / 48
    let surface = 52 - 52 * level
    let wavelength = 24.0
    var path = Path()
    var started = false
    for x in stride(from: -24.0, through: 72.0, by: 2.0) {
      let y = surface + 1.8 * sin(2 * .pi * ((x / wavelength) - wavePhase))
      let point = CGPoint(x: rect.minX + x * scale, y: rect.minY + y * scale)
      if started { path.addLine(to: point) } else { path.move(to: point); started = true }
    }
    path.addLine(to: CGPoint(x: rect.minX + 72 * scale, y: rect.minY + 120 * scale))
    path.addLine(to: CGPoint(x: rect.minX - 24 * scale, y: rect.minY + 120 * scale))
    path.closeSubpath()
    return path
  }
}

#Preview {
  HStack(spacing: 24) {
    LiquidStarIcon(isFavorite: false)
    LiquidStarIcon(isFavorite: true)
    LiquidStarIcon(isFavorite: true).environment(\.dynamicTypeSize, .accessibility3)
  }
  .padding()
}
