import Foundation
@testable import TheRecruitingCompass

/// Records what was asked and answers from closures a test replaces.
@MainActor
final class FakeParentPlaybookService: ParentPlaybookManaging {
  nonisolated deinit {}

  struct TipRequest: Equatable {
    let athleteId: String
    let today: String
  }

  var tipRequests: [TipRequest] = []
  var dismissed: [String] = []
  var saved: [Bool] = []

  var answerTip: (String) async throws -> ParentTip? = { _ in nil }
  var answerDismiss: () async throws -> Void = {}
  var answerTipsOn: () async throws -> Bool = { true }
  var answerSave: () async throws -> Void = {}
  var answerTips: () async throws -> [ParentTip] = { [] }

  func tip(athleteId: String, today: String) async throws -> ParentTip? {
    tipRequests.append(TipRequest(athleteId: athleteId, today: today))
    return try await answerTip(athleteId)
  }

  func dismiss(tipId: String) async throws {
    dismissed.append(tipId)
    try await answerDismiss()
  }

  func tipsOn() async throws -> Bool {
    try await answerTipsOn()
  }

  func setTipsOn(_ tipsOn: Bool) async throws {
    saved.append(tipsOn)
    try await answerSave()
  }

  func allTips() async throws -> [ParentTip] {
    try await answerTips()
  }

  nonisolated static func tip(_ id: String) -> ParentTip {
    ParentTip(id: id, body: "Body of \(id)", link: .init(label: "Open", to: "/schools"))
  }
}
