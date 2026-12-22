import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// THROWAWAY TEST for planning/2026-12-22-share-extension-design.md, build step 1. Do not ship.
/// Shows what Safari passes to a share extension; it saves nothing and makes no network calls.
final class ShareViewController: UIViewController {
  private let model = PageTestModel()

  override func viewDidLoad() {
    super.viewDidLoad()
    let host = UIHostingController(rootView: PageTestView(model: model) { [weak self] in
      self?.extensionContext?.completeRequest(returningItems: nil)
    })
    addChild(host)
    host.view.frame = view.bounds
    host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    view.addSubview(host.view)
    host.didMove(toParent: self)
    loadPage()
  }

  private func loadPage() {
    let items = (extensionContext?.inputItems ?? []).compactMap { $0 as? NSExtensionItem }
    let providers = items.flatMap { $0.attachments ?? [] }
    let title = items.first?.attributedContentText?.string ?? ""
    let pageType = UTType.propertyList.identifier
    let urlType = UTType.url.identifier

    // Safari offers the JavaScript results as a property list; other apps offer only a URL.
    if let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(pageType) }) {
      provider.loadItem(forTypeIdentifier: pageType, options: nil) { [weak self] item, _ in
        let results = (item as? NSDictionary)?[NSExtensionJavaScriptPreprocessingResultsKey] as? [String: Any]
        self?.finish(with: results.map { CapturedPage(javaScriptResults: $0) })
      }
    } else if let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(urlType) }) {
      provider.loadItem(forTypeIdentifier: urlType, options: nil) { [weak self] item, _ in
        self?.finish(with: (item as? URL).map { CapturedPage(url: $0.absoluteString, title: title) })
      }
    } else {
      finish(with: nil)
    }
  }

  /// Item providers call back on a background queue.
  nonisolated private func finish(with page: CapturedPage?) {
    Task { @MainActor [weak self] in
      self?.model.state = page.map { .loaded($0) } ?? .failed
    }
  }
}
