import Foundation
import LocalAuthentication

enum BiometricError: LocalizedError {
  case notAvailable
  case lockout
  case cancelled
  case failed

  var errorDescription: String? { message(for: .current) }

  func message(for biometry: LABiometryType) -> String? {
    switch self {
    case .notAvailable:
      return String(localized: "\(biometry.displayName) isn’t available. Turn it on in Settings, or use your password.")
    case .lockout:
      return String(
        localized: "Too many tries. Lock your device, unlock it with your passcode, then try again. Or use your password.")
    case .cancelled:
      return nil
    case .failed:
      return String(localized: "\(biometry.displayName) didn’t recognize you. Try again, or use your password.")
    }
  }
}

extension BiometricError: Equatable {}

extension BiometricError {
  init(_ code: LAError.Code) {
    switch code {
    case .biometryLockout: self = .lockout
    // The app went to the background before the prompt could appear. Nobody failed, so stay on the lock.
    case .userCancel, .appCancel, .systemCancel, .notInteractive: self = .cancelled
    case .biometryNotAvailable, .biometryNotEnrolled, .passcodeNotSet: self = .notAvailable
    default: self = .failed
    }
  }

  /// `canEvaluatePolicy` said no. After too many failed scans that is a lockout, not a missing Face ID.
  init(cannotStart error: NSError?) {
    self = (error as? LAError).map { BiometricError($0.code) } ?? .notAvailable
  }
}
