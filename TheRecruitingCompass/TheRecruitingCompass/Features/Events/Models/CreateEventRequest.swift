import Foundation

struct CreateEventRequest: RetryableCreate {
  var id: String?
  let type: String
  let name: String
  let startDate: String
  let endDate: String?
  let startTime: String?
  let endTime: String?
  let checkinTime: String?
  let schoolId: String?
  let location: String?
  let address: String?
  let city: String?
  let state: String?
  let url: String?
  let description: String?
  let eventSource: String?
  let cost: Double?
  let registered: Bool
  let attended: Bool
  let performanceNotes: String?
  let userId: String
  let familyUnitId: String?

  static let ownerColumns: Set = ["user_id", "family_unit_id"]
  static let columns = CodingKeys.allCases.map(\.rawValue)
  /// Not `user_id`: a trigger can hand a parent's event to the athlete.
  var retryMatch: [String: String] { familyUnitId.map { ["family_unit_id": $0] } ?? ["user_id": userId] }

  enum CodingKeys: String, CodingKey, CaseIterable {
    case id, type, name, location, address, city, state, url, description, cost, registered, attended
    case startDate = "start_date"
    case endDate = "end_date"
    case startTime = "start_time"
    case endTime = "end_time"
    case checkinTime = "checkin_time"
    case schoolId = "school_id"
    case eventSource = "event_source"
    case performanceNotes = "performance_notes"
    case userId = "user_id"
    case familyUnitId = "family_unit_id"
  }

  static func from(formData: CreateEventData, userId: String, familyUnitId: String?) -> CreateEventRequest {
    CreateEventRequest(
      type: formData.type?.rawValue ?? "",
      name: formData.name.trimmingCharacters(in: .whitespaces),
      startDate: formData.startDate.map(dateString) ?? "",
      endDate: endDate(of: formData).map(dateString),
      startTime: formData.startTime.map(timeString),
      endTime: formData.endTime.map(timeString),
      checkinTime: formData.checkinTime.map(timeString),
      schoolId: formData.schoolId,
      location: formData.location.isEmpty ? nil : formData.location,
      address: formData.address.isEmpty ? nil : formData.address,
      city: formData.city.isEmpty ? nil : formData.city,
      state: formData.state.isEmpty ? nil : formData.state.uppercased(),
      url: formData.url.isEmpty ? nil : formData.url,
      description: formData.description.isEmpty ? nil : formData.description,
      eventSource: formData.eventSource?.rawValue,
      cost: Double(formData.cost),
      registered: formData.registered,
      attended: formData.attended,
      performanceNotes: formData.performanceNotes.isEmpty ? nil : formData.performanceNotes,
      userId: userId,
      familyUnitId: familyUnitId
    )
  }

  /// An end time earlier in the day than the start is after midnight, so it ends the next day: 11:30 PM to 12:30 AM
  /// must not be saved as ending before it starts.
  private static func endDate(of formData: CreateEventData) -> Date? {
    guard let start = formData.startDate, let startTime = formData.startTime, let endTime = formData.endTime,
          timeString(endTime) < timeString(startTime),
          dateString(formData.endDate ?? start) == dateString(start)
    else { return formData.endDate }
    return Calendar.current.date(byAdding: .day, value: 1, to: start)
  }

  private nonisolated static func dateString(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter.string(from: date)
  }

  private nonisolated static func timeString(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "HH:mm"
    return formatter.string(from: date)
  }
}
