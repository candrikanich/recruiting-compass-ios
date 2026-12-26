import Foundation

/// What the dashboard renders, mapped from one `DashboardSummary` into the same types the per-table reads produce,
/// so the views don't know which path loaded them. Fields the summary doesn't carry (owner ids, audit timestamps,
/// notes) are left empty; the dashboard widgets only read what the contract returns.
struct DashboardBody: Sendable {
  let stats: DashboardStats
  let events: [FullEvent]
  let schools: [School]
  let coachesNeedingFollowup: [Coach]
  /// All coaches who need follow-up; `coachesNeedingFollowup` is only the first page of them.
  let followupTotal: Int
  let coachTotal: Int
  let interactionTrends: [InteractionTrend]
  let interactionTrendsLastDate: Date?
  let metrics: [PerformanceMetric]
}

extension DashboardSummary {
  func body(familyUnitId: String, now: Date = .now, calendar: Calendar = .current) -> DashboardBody {
    let counts = counts ?? Counts.empty
    let offersTotal = counts.offersTotal ?? 0
    let offersAccepted = counts.offersAccepted ?? 0
    let stats = DashboardStats(
      coachCount: counts.coaches ?? 0,
      schoolCount: counts.schools ?? 0,
      interactionCount: counts.interactions ?? 0,
      upcomingEventCount: counts.eventsUpcoming ?? 0,
      totalOffers: offersTotal,
      acceptedOffers: offersAccepted,
      acceptanceRate: offersTotal > 0 ? Double(offersAccepted) / Double(offersTotal) : nil,
      schoolsWithOffers: counts.schoolsWithOffers ?? 0,
      interactionsThisMonth: counts.interactionsThisMonth ?? 0
    )

    let trendSummary = InteractionTrendWindow.summarize(
      (interactions30d ?? []).map { $0.interaction(familyUnitId: familyUnitId) }, now: now, calendar: calendar
    )
    // The 30-day window carries the newest interaction unless it is empty; then the server's `last_contact_at`
    // (any age) stands in for the separate "latest interaction" read.
    let lastDate = trendSummary.trends.isEmpty ? lastContactAt.flatMap(Self.parseTimestamp) : trendSummary.lastInteractionDate

    let followupItems = coachFollowup?.items ?? []
    return DashboardBody(
      stats: stats,
      events: (upcomingEvents ?? []).map { $0.fullEvent() },
      schools: (schools ?? []).map { $0.school(familyUnitId: familyUnitId) },
      coachesNeedingFollowup: followupItems.map { $0.coach() },
      followupTotal: max(coachFollowup?.total ?? 0, followupItems.count),
      coachTotal: counts.coaches ?? 0,
      interactionTrends: trendSummary.trends,
      interactionTrendsLastDate: lastDate,
      metrics: (metricsRecent ?? []).compactMap { $0.metric() }
    )
  }

  static func parseTimestamp(_ string: String) -> Date? {
    Interaction.iso8601Formatter.date(from: string) ?? Interaction.iso8601FallbackFormatter.date(from: string)
  }
}

extension DashboardSummary.Counts {
  static let empty = DashboardSummary.Counts(
    schools: nil, coaches: nil, interactions: nil, interactionsThisMonth: nil, eventsTotal: nil,
    eventsUpcoming: nil, offersTotal: nil, offersAccepted: nil, schoolsWithOffers: nil, videoLinks: nil
  )
}

private extension DashboardSummary.EventRow {
  func fullEvent() -> FullEvent {
    FullEvent(
      id: id, name: name ?? "", type: type ?? "", schoolId: schoolId, location: location, address: nil, city: nil,
      state: nil, startDate: startDate ?? "", startTime: nil, endDate: endDate, endTime: nil, checkinTime: nil,
      url: nil, description: nil, eventSource: nil, cost: nil, registered: registered ?? false, attended: false,
      performanceNotes: nil, userId: "", createdAt: "", coachesPresent: nil, updatedAt: ""
    )
  }
}

private extension DashboardSummary.SchoolRow {
  var academicInfo: AcademicInfo? {
    guard studentSize != nil || latitude != nil || longitude != nil else { return nil }
    return AcademicInfo(latitude: latitude, longitude: longitude, studentSize: studentSize)
  }

  func school(familyUnitId: String) -> School {
    School(
      id: id, userId: "", name: name ?? "", location: nil, city: city, state: state, division: division,
      conference: conference, ranking: nil, isFavorite: isFavorite ?? false, website: nil, faviconUrl: faviconUrl,
      twitterHandle: nil, instagramHandle: nil, ncaaId: nil, status: status ?? "", statusChangedAt: statusChangedAt,
      notes: nil, pros: [], cons: [], offerDetails: nil,
      academicInfo: academicInfo, amenities: nil, coachingPhilosophy: nil,
      coachingStyle: nil, recruitingApproach: nil, communicationStyle: nil, successMetrics: nil,
      familyUnitId: familyUnitId, createdBy: nil, updatedBy: nil, createdAt: "", updatedAt: ""
    )
  }
}

private extension DashboardSummary.InteractionRow {
  func interaction(familyUnitId: String) -> Interaction {
    Interaction(
      id: id, type: type.flatMap(InteractionType.init(rawValue:)) ?? .unknown,
      direction: direction.flatMap(Direction.init(rawValue:)) ?? .unknown, schoolId: schoolId, coachId: nil,
      subject: nil, content: nil, sentiment: nil, occurredAt: occurredAt, loggedBy: nil, attachments: nil,
      familyUnitId: familyUnitId, createdAt: createdAt ?? "", updatedAt: nil
    )
  }
}

private extension DashboardSummary.CoachRow {
  func coach() -> Coach {
    Coach(
      id: id, firstName: firstName ?? "", lastName: lastName ?? "", email: email, phone: phone, position: role,
      schoolId: schoolId ?? "", lastContactDate: lastContactDate, createdAt: "", updatedAt: ""
    )
  }
}

private extension DashboardSummary.MetricRow {
  /// A row missing its type, value or a readable date can't be shown honestly (a null value is not 0, a null date
  /// is not 1970), so it is dropped. `unit` may legitimately be null.
  func metric() -> PerformanceMetric? {
    guard let metricType, let value, let recordedDate = recordedDate.flatMap(PerformanceMetric.decodeDate(from:))
    else { return nil }
    return PerformanceMetric(
      id: id, userId: "", metricType: MetricType(rawValue: metricType), value: value, unit: unit ?? "",
      recordedDate: recordedDate, eventId: nil, verified: verified ?? false, notes: nil, createdAt: recordedDate,
      updatedAt: recordedDate
    )
  }
}
