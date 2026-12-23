import Foundation
import OSLog
import UniformTypeIdentifiers

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "ShareExtension")

/// Reads what the share sheet passed in.
@MainActor
final class SharedAttachments {
  private let copies = FileManager.default.temporaryDirectory.appending(
    path: UUID().uuidString, directoryHint: .isDirectory)

  /// A PDF comes first: Safari also gives its address. Then the page, then a bare link.
  func content(of items: [NSExtensionItem]) async -> SharedContent? {
    let providers = items.flatMap { $0.attachments ?? [] }
    if let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.pdf.identifier) }),
       let file = await copyPDF(from: provider) {
      return .pdf(file)
    }
    if let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.propertyList.identifier) }),
       let page = await page(from: provider) {
      return page
    }
    // A file's own address is a URL too, and may come before the link.
    let links = providers.filter {
      $0.hasItemConformingToTypeIdentifier(UTType.url.identifier)
        && !$0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
    }
    guard let provider = links.first, let url = await link(from: provider) else { return nil }
    return SharedContent(link: url, title: items.first?.attributedContentText?.string ?? "")
  }

  func deleteCopies() {
    try? FileManager.default.removeItem(at: copies)
  }

  /// The system deletes its file as soon as the callback returns, so it is copied inside it.
  private func copyPDF(from provider: NSItemProvider) async -> URL? {
    let folder = copies
    let suggestedName = provider.suggestedName
    return await withCheckedContinuation { continuation in
      _ = provider.loadFileRepresentation(forTypeIdentifier: UTType.pdf.identifier) { file, error in
        guard let file else {
          logger.error("Couldn't read a shared PDF: \(error?.localizedDescription ?? "no file")")
          return continuation.resume(returning: nil)
        }
        let copy = folder.appending(path: Self.fileName(suggestedName ?? file.lastPathComponent))
        do {
          try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
          try FileManager.default.copyItem(at: file, to: copy)
          continuation.resume(returning: copy)
        } catch {
          logger.error("Couldn't copy a shared PDF: \(error.localizedDescription)")
          continuation.resume(returning: nil)
        }
      }
    }
  }

  /// The suggested name often has no extension, and nothing stops it from holding a slash.
  nonisolated private static func fileName(_ name: String) -> String {
    let name = name.replacing("/", with: "-")
    return name.lowercased().hasSuffix(".pdf") ? name : "\(name).pdf"
  }

  private func page(from provider: NSItemProvider) async -> SharedContent? {
    await withCheckedContinuation { continuation in
      provider.loadItem(forTypeIdentifier: UTType.propertyList.identifier, options: nil) { item, _ in
        let results = (item as? NSDictionary)?[NSExtensionJavaScriptPreprocessingResultsKey] as? [String: Any]
        continuation.resume(returning: results.flatMap { SharedContent(javaScriptResults: $0) })
      }
    }
  }

  private func link(from provider: NSItemProvider) async -> URL? {
    await withCheckedContinuation { continuation in
      provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, _ in
        continuation.resume(returning: item as? URL)
      }
    }
  }
}
