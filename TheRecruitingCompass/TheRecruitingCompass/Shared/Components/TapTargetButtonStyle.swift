import SwiftUI

/// Grows the area a small button responds to, keeping its usual look, disabled state and VoiceOver text.
///
/// A `.frame` or background applied outside a `Button` only looks bigger: just the label responds to a tap. This sizes
/// the label itself.
struct TapTargetButtonStyle: PrimitiveButtonStyle {
  enum Look {
    case borderless
    case plain
    case bordered
  }

  static let minimum: CGFloat = 44
  /// What `.bordered` adds above and below its label.
  private static let borderedPadding: CGFloat = 14

  var look: Look = .borderless

  func makeBody(configuration: Configuration) -> some View {
    switch look {
    case .borderless: sized(configuration).buttonStyle(.borderless)
    case .plain: sized(configuration).buttonStyle(.plain)
    case .bordered: sized(configuration).buttonStyle(.bordered)
    }
  }

  private func sized(_ configuration: Configuration) -> some View {
    Button(role: configuration.role, action: configuration.trigger) {
      configuration.label
        .frame(
          minWidth: look == .bordered ? nil : Self.minimum,
          minHeight: look == .bordered ? Self.minimum - Self.borderedPadding : Self.minimum
        )
        .contentShape(Rectangle())
    }
  }
}

extension PrimitiveButtonStyle where Self == TapTargetButtonStyle {
  static var tapTarget: TapTargetButtonStyle { TapTargetButtonStyle() }
  static var plainTapTarget: TapTargetButtonStyle { TapTargetButtonStyle(look: .plain) }
  static var borderedTapTarget: TapTargetButtonStyle { TapTargetButtonStyle(look: .bordered) }
}
