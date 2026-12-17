import SwiftUI

/// Geometry and timing for the stretching pill. Pure so the stagger rules are testable.
enum PillGlide {
  static let travelDuration = 0.3
  /// How long the trailing edge of the move waits before it catches up.
  static let catchUpDelay = 0.11

  struct Edges: Equatable {
    var leading: Double
    var trailing: Double
  }

  /// Pill edges as fractions of the track for the segment at `index`.
  static func edges(index: Int, count: Int) -> Edges {
    let count = Double(max(count, 1))
    let index = Double(min(max(index, 0), max(Int(count) - 1, 0)))
    return Edges(leading: index / count, trailing: (index + 1) / count)
  }

  /// The edge facing the destination leaves immediately; the other follows after `catchUpDelay`.
  static func delays(from oldIndex: Int, to newIndex: Int) -> (leading: Double, trailing: Double) {
    newIndex >= oldIndex ? (leading: catchUpDelay, trailing: 0) : (leading: 0, trailing: catchUpDelay)
  }
}

/// Segmented control whose selection pill stretches toward the new segment, then catches up, instead of sliding
/// rigidly. Each segment is a button with the selected trait, so VoiceOver reads it as a selectable control.
struct SlidingSegmentedControl<Value: Hashable>: View {
  struct Option: Identifiable {
    let value: Value
    let title: String
    var id: Value { value }
  }

  let label: String
  let options: [Option]
  @Binding var selection: Value

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var pill: PillGlide.Edges
  private let inset: CGFloat = 3

  init(label: String, options: [Option], selection: Binding<Value>) {
    self.label = label
    self.options = options
    _selection = selection
    let index = options.firstIndex { $0.value == selection.wrappedValue } ?? 0
    _pill = State(initialValue: PillGlide.edges(index: index, count: options.count))
  }

  var body: some View {
    ZStack(alignment: .leading) {
      RoundedRectangle(cornerRadius: 10).fill(Color.Surface.muted)
      GeometryReader { proxy in
        let width = proxy.size.width
        let edges = pill
        RoundedRectangle(cornerRadius: 8)
          .fill(Color.Surface.card)
          .shadow(color: .black.opacity(0.14), radius: 2, y: 1)
          .frame(width: max(0, (edges.trailing - edges.leading) * width))
          .offset(x: edges.leading * width)
          .accessibilityHidden(true)
      }
      .padding(inset)
      HStack(spacing: 0) {
        ForEach(options) { option in
          Button {
            selection = option.value
          } label: {
            Text(option.title)
              .font(.brand(.subheadline, weight: .semibold))
              .foregroundStyle(option.value == selection ? Color.primary : Color.secondary)
              .frame(maxWidth: .infinity, minHeight: 44)
              .contentShape(.rect)
          }
          .buttonStyle(.plain)
          .accessibilityAddTraits(option.value == selection ? .isSelected : [])
        }
      }
      .padding(inset)
    }
    .sensoryFeedback(.selection, trigger: selection)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(label)
    .onChange(of: selection) { old, new in glide(from: old, to: new) }
  }

  private func index(of value: Value) -> Int {
    options.firstIndex { $0.value == value } ?? 0
  }

  private func glide(from old: Value, to new: Value) {
    let target = PillGlide.edges(index: index(of: new), count: options.count)
    guard !reduceMotion else {
      pill = target
      return
    }
    pill = PillGlide.edges(index: index(of: old), count: options.count)
    let delays = PillGlide.delays(from: index(of: old), to: index(of: new))
    let spring = Animation.timingCurve(0.3, 0.7, 0.4, 1, duration: PillGlide.travelDuration)
    withAnimation(spring.delay(delays.leading)) { pill.leading = target.leading }
    withAnimation(spring.delay(delays.trailing)) { pill.trailing = target.trailing }
  }
}
