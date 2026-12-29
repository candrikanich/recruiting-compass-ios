import Foundation

struct NewOfferFormState: Sendable {
  var schoolId: String?
  var offerType: OfferType = .scholarship
  var status: OfferStatus = .pending
  var scholarshipPercentage: Int = 0
  var scholarshipAmount: String = ""
  var offerDate: Date = Date.now
  var hasDeadline: Bool = false
  var deadlineDate: Date = Calendar.current.date(byAdding: .month, value: 1, to: Date.now) ?? Date.now
  var notes: String = ""

  /// The percentage as typed. Blank means none, and anything over 100 is kept so validation can say so.
  var scholarshipPercentageText: String {
    get { scholarshipPercentage == 0 ? "" : String(scholarshipPercentage) }
    set {
      let whole = newValue.prefix { $0 != "." && $0 != "," }
      scholarshipPercentage = Int(whole.filter(\.isNumber).prefix(4)) ?? 0
    }
  }

  var validationErrors: [String] {
    var errors: [String] = []
    if schoolId == nil {
      errors.append(String(localized: "Please select a school"))
    }
    if scholarshipPercentage < 0 || scholarshipPercentage > 100 {
      errors.append(String(localized: "Scholarship percentage must be 0-100"))
    }
    if !scholarshipAmount.isEmpty, Double(scholarshipAmount) == nil {
      errors.append(String(localized: "Scholarship amount must be a valid number"))
    }
    return errors
  }

  var isValid: Bool {
    validationErrors.isEmpty
  }

  mutating func reset() {
    schoolId = nil
    offerType = .scholarship
    status = .pending
    scholarshipPercentage = 0
    scholarshipAmount = ""
    offerDate = Date.now
    hasDeadline = false
    deadlineDate = Calendar.current.date(byAdding: .month, value: 1, to: Date.now) ?? Date.now
    notes = ""
  }
}
