import XCTest
@testable import TheRecruitingCompass

final class PendingNextUpLinkTests: XCTestCase {
  nonisolated deinit {}

  func test_coldStart_waitsForTheSession_thenOpens() {
    var link = PendingNextUpLink()
    link.receive(.events, isCheckingSession: true, isAuthenticated: false)
    link.sessionCheckEnded(isAuthenticated: true)
    XCTAssertEqual(link.ready(isLocked: false), .events)
  }

  func test_coldStart_withNoSession_isForgotten() {
    var link = PendingNextUpLink()
    link.receive(.events, isCheckingSession: true, isAuthenticated: false)
    link.sessionCheckEnded(isAuthenticated: false)
    XCTAssertNil(link.destination)
  }

  func test_tapWhileSignedOut_isForgotten() {
    var link = PendingNextUpLink()
    link.receive(.events, isCheckingSession: false, isAuthenticated: false)
    XCTAssertNil(link.destination)
  }

  func test_tapWhileSignedIn_opensOnce() {
    var link = PendingNextUpLink()
    link.receive(.addSchool, isCheckingSession: false, isAuthenticated: true)
    XCTAssertEqual(link.ready(isLocked: false), .addSchool)
    link.clear()
    XCTAssertNil(link.ready(isLocked: false))
  }

  func test_whileLocked_waitsForFaceID() {
    var link = PendingNextUpLink()
    link.receive(.addSchool, isCheckingSession: false, isAuthenticated: true)
    XCTAssertNil(link.ready(isLocked: true))
    XCTAssertEqual(link.ready(isLocked: false), .addSchool)
  }
}
