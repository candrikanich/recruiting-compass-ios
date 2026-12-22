import Foundation
import LocalAuthentication

enum BiometricError: LocalizedError {
  case notAvailable
  case lockout
  case cancelled
  case failed

  var errorDescription: String? {
    switch self {
    case .notAvailable: return "Biometric authentication is not available on this device"
    case .lockout:      return "Too many failed attempts. Please sign in with your password."
    case .cancelled:    return nil
    case .failed:       return "Biometric authentication failed"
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
    case .biometryNotAvailable, .biometryNotEnrolled: self = .notAvailable
    default: self = .failed
    }
  }
}
