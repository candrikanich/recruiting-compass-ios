import LocalAuthentication

extension LABiometryType {
  /// The sensor this device has. `biometryType` is only filled in after asking whether it can be used.
  static var current: LABiometryType {
    let context = LAContext()
    _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
    return context.biometryType
  }

  /// Apple's product name, which is not translated.
  var displayName: String {
    switch self {
    case .touchID: return "Touch ID"
    case .opticID: return "Optic ID"
    default: return "Face ID"
    }
  }

  var systemImage: String {
    switch self {
    case .touchID: return "touchid"
    case .opticID: return "opticid"
    default: return "faceid"
    }
  }
}
