#if DEBUG
import UIKit

/// Debug-only: lists what VoiceOver would visit, by walking UIKit's accessibility tree in-process.
/// XCUITest cannot answer this: its hierarchy also lists views that VoiceOver skips (`.accessibilityHidden`,
/// children of `.accessibilityElement(children: .ignore)`).
@MainActor
enum VoiceOverProbe {
  static let reportIdentifier = "voiceover-probe-report"

  /// Labels of the elements VoiceOver would focus, in traversal order, for the app's key window.
  static func focusableLabels() -> [String] {
    let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
    guard let root = windows.first(where: \.isKeyWindow) ?? windows.first else { return [] }
    return focusableLabels(in: root)
  }

  /// Labels of the elements VoiceOver would focus under `root`, in traversal order.
  static func focusableLabels(in root: UIView) -> [String] {
    focusable(in: root)
  }

  private static func focusable(in node: NSObject) -> [String] {
    if (node as? UIAccessibilityIdentification)?.accessibilityIdentifier == reportIdentifier
      || node.accessibilityElementsHidden { return [] }
    if node.isAccessibilityElement { return [node.accessibilityLabel ?? ""] }
    if let elements = node.accessibilityElements as? [NSObject] {
      return elements.flatMap(focusable(in:))
    }
    let count = node.accessibilityElementCount()
    if count != NSNotFound, count > 0 {
      return (0..<count).compactMap { node.accessibilityElement(at: $0) as? NSObject }.flatMap(focusable(in:))
    }
    guard let view = node as? UIView else { return [] }
    return view.subviews.flatMap(focusable(in:))
  }
}
#endif
