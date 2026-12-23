import SwiftUI
import UIKit

/// Opened by the share sheet. It keeps the shared thing on this phone for review in the app, and makes no network calls.
final class ShareViewController: UIViewController {
  private let model = ShareFormModel()
  private let attachments = SharedAttachments()

  override func viewDidLoad() {
    super.viewDidLoad()
    let host = UIHostingController(rootView: ShareFormView(
      model: model,
      onCancel: { [weak self] in
        self?.attachments.deleteCopies()
        self?.extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
      },
      onSaved: { [weak self] in
        self?.attachments.deleteCopies()
        self?.extensionContext?.completeRequest(returningItems: nil)
      }))
    addChild(host)
    host.view.frame = view.bounds
    host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    view.addSubview(host.view)
    host.didMove(toParent: self)

    let items = (extensionContext?.inputItems ?? []).compactMap { $0 as? NSExtensionItem }
    Task { [model, attachments] in
      model.received(await attachments.content(of: items))
    }
  }
}
