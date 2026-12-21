import StoreKit
import XCTest
@testable import TheRecruitingCompass

final class TestFlightGateTests: XCTestCase {
  func test_sandboxEnvironmentIsTestFlight() {
    XCTAssertTrue(TestFlightGate.isTestFlight(environment: .sandbox))
  }

  func test_productionEnvironmentIsNotTestFlight() {
    XCTAssertFalse(TestFlightGate.isTestFlight(environment: .production))
  }

  func test_xcodeEnvironmentIsNotTestFlight() {
    XCTAssertFalse(TestFlightGate.isTestFlight(environment: .xcode))
  }

  func test_unknownEnvironmentFailsClosed() {
    XCTAssertFalse(TestFlightGate.isTestFlight(environment: nil))
  }
}
