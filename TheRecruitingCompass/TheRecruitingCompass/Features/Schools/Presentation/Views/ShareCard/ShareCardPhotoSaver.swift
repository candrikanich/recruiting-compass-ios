import Photos
import UIKit

/// Saves with add-only photo library access (`NSPhotoLibraryAddUsageDescription`); the app never reads the library.
enum ShareCardPhotoSaver {
  enum Outcome: Equatable {
    case saved
    case denied
    case failed
  }

  static func save(_ image: UIImage) async -> Outcome {
    let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
    guard status == .authorized || status == .limited else { return .denied }
    do {
      try await PHPhotoLibrary.shared().performChanges {
        PHAssetChangeRequest.creationRequestForAsset(from: image)
      }
      return .saved
    } catch {
      return .failed
    }
  }
}
