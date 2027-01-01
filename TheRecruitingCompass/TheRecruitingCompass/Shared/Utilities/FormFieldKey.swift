/// Raw values double as the fields' focus IDs.
enum FormFieldKey: String {
  case email
  case password
  case firstName
  case lastName
  case confirmPassword
  case familyCode
  case newPassword
  case dateOfBirth
  case primarySport
  case graduationYear
  case zipCode
  case guardianEmail
  case signupPassword
  case signupConfirmPassword
}

extension [FormFieldKey: String] {
  /// The first field showing an error, in on-screen order.
  func firstInvalid(in order: [FormFieldKey]) -> FormFieldKey? {
    order.first { self[$0] != nil }
  }
}
