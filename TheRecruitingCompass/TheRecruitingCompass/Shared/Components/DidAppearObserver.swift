import SwiftUI

extension View {
  /// Runs once the view is in the window. `onAppear` runs earlier, and UIKit drops a sheet asked for that soon.
  func onDidAppear(_ action: @escaping () -> Void) -> some View {
    background(DidAppearObserver(action: action).accessibilityHidden(true))
  }
}

private struct DidAppearObserver: UIViewControllerRepresentable {
  let action: () -> Void

  func makeUIViewController(context: Context) -> Controller { Controller() }

  func updateUIViewController(_ controller: Controller, context: Context) {
    controller.action = action
  }

  final class Controller: UIViewController {
    var action: () -> Void = {}

    nonisolated deinit {}

    override func viewDidLoad() {
      super.viewDidLoad()
      view.isUserInteractionEnabled = false
      view.backgroundColor = .clear
    }

    override func viewDidAppear(_ animated: Bool) {
      super.viewDidAppear(animated)
      action()
    }
  }
}
