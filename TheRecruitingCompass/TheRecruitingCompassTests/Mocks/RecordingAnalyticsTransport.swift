import Foundation
@testable import TheRecruitingCompass

/// Lock-guarded so analytics calls from any thread can't race the assertions.
final class RecordingTransport: AnalyticsTransport, @unchecked Sendable {
  struct Event { let name: String; let properties: [String: Any] }
  typealias Identify = (userId: String, properties: [String: Any])

  private let lock = NSLock()
  private var recordedEvents: [Event] = []
  private var recordedIdentifies: [Identify] = []
  private var recordedUnsets: [[String]] = []
  private var recordedOrder: [String] = []
  private var recordedResetCount = 0
  private var recordedClearCount = 0
  private var recordedOptOutCount = 0
  private var recordedOptInCount = 0
  private var recordedScreens: [Event] = []

  private func locked<T>(_ body: () -> T) -> T {
    lock.lock()
    defer { lock.unlock() }
    return body()
  }

  var events: [Event] { locked { recordedEvents } }
  var identifies: [Identify] { locked { recordedIdentifies } }
  var unsets: [[String]] { locked { recordedUnsets } }
  var order: [String] { locked { recordedOrder } }
  var resetCount: Int { locked { recordedResetCount } }
  var clearPersistedCount: Int { locked { recordedClearCount } }
  var optOutCount: Int { locked { recordedOptOutCount } }
  var optInCount: Int { locked { recordedOptInCount } }
  var screens: [Event] { locked { recordedScreens } }

  func identify(userId: String, properties: [String: Any]) {
    locked {
      recordedOrder.append("identify")
      recordedIdentifies.append((userId, properties))
    }
  }

  func reset() {
    locked {
      recordedOrder.append("reset")
      recordedResetCount += 1
    }
  }

  func optOut() {
    locked {
      recordedOrder.append("optOut")
      recordedOptOutCount += 1
    }
  }

  func optIn() {
    // Deliberately absent from `order`: it fires on every identify and would drown the sequencing asserts.
    locked {
      recordedOptInCount += 1
    }
  }

  func clearRecordedCalls() {
    locked {
      recordedOrder = []
      recordedOptInCount = 0
    }
  }

  func recordOrder(_ label: String) { locked { recordedOrder.append(label) } }
  func unsetPersonProperties(_ keys: [String]) { locked { recordedUnsets.append(keys) } }

  func clearPersistedPersonProperties() {
    locked {
      recordedOrder.append("clearPersisted")
      recordedClearCount += 1
    }
  }

  func capture(_ event: String, properties: [String: Any]) {
    locked {
      recordedOrder.append(event)
      recordedEvents.append(Event(name: event, properties: properties))
    }
  }

  func screen(_ name: String, properties: [String: Any]) {
    locked { recordedScreens.append(Event(name: name, properties: properties)) }
  }

  func events(named name: String) -> [Event] { events.filter { $0.name == name } }
}

/// Swaps in a recording transport and an isolated "already sent" store; call `restore()` in tearDown.
@MainActor
final class AnalyticsHarness {
  let transport = RecordingTransport()
  private let originalTransport = Analytics.transport
  private let originalDefaults = Analytics.defaults
  private let suite = "analytics-harness-\(UUID().uuidString)"

  init() {
    Analytics.transport = transport
    Analytics.applyConsent(optOut: false)
    transport.clearRecordedCalls()
    Analytics.defaults = UserDefaults(suiteName: suite) ?? .standard
  }

  func restore() {
    Analytics.applyConsent(optOut: false)
    Analytics.transport = originalTransport
    Analytics.defaults.removePersistentDomain(forName: suite)
    Analytics.defaults = originalDefaults
  }
}
