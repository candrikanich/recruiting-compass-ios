import Helpers
import Supabase
import XCTest
@testable import TheRecruitingCompass

final class DatabaseErrorClassificationTests: XCTestCase {
  nonisolated deinit {}

  private func httpError(status: Int) -> HTTPError {
    let url = URL(string: "https://example.invalid/rest/v1/schools")!
    let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
    return HTTPError(data: Data(), response: response)
  }

  func testIsPermissionDenied_postgrest42501_isTrue() {
    XCTAssertTrue(isPermissionDenied(PostgrestError(code: "42501", message: "rls")))
  }

  func testIsPermissionDenied_http403_isTrue() {
    XCTAssertTrue(isPermissionDenied(httpError(status: 403)))
  }

  func testIsPermissionDenied_http500_isFalse() {
    XCTAssertFalse(isPermissionDenied(httpError(status: 500)))
  }

  func testIsPermissionDenied_otherPostgrestCode_isFalse() {
    XCTAssertFalse(isPermissionDenied(PostgrestError(code: "22P02", message: "invalid uuid")))
  }

  func testIsPermissionDenied_plainError_isFalse() {
    XCTAssertFalse(isPermissionDenied(URLError(.notConnectedToInternet)))
  }

  func testIsAccessDenied_everyRefusal_isTrue() {
    for code in ["42501", "PGRST301", "PGRST302", "PGRST303"] {
      XCTAssertTrue(isAccessDenied(PostgrestError(code: code, message: "")), code)
    }
    for statusCode in [401, 403] {
      XCTAssertTrue(isAccessDenied(httpError(status: statusCode)), "\(statusCode)")
    }
  }

  func testIsAccessDenied_aFailureToAnswer_isFalse() {
    for code in ["PGRST116", "PGRST300", "57014", "22P02"] {
      XCTAssertFalse(isAccessDenied(PostgrestError(code: code, message: "")), code)
    }
    XCTAssertFalse(isAccessDenied(PostgrestError(message: "no code")))
    for statusCode in [400, 404, 429, 500, 503] {
      XCTAssertFalse(isAccessDenied(httpError(status: statusCode)), "\(statusCode)")
    }
    XCTAssertFalse(isAccessDenied(URLError(.notConnectedToInternet)))
    XCTAssertFalse(isAccessDenied(CancellationError()))
  }
}
