import XCTest
@testable import RoutePilot

final class RetentionPolicyTests: XCTestCase {
  func testNilArchivedAtIsNotExpired() {
    XCTAssertFalse(RetentionPolicy.isExpired(nil, now: Date()))
  }

  func testSixDaysIsNotExpired() {
    let now = Date()
    let archivedAt = now.addingTimeInterval(-6 * 24 * 60 * 60)
    XCTAssertFalse(RetentionPolicy.isExpired(archivedAt, now: now))
  }

  func testEightDaysIsExpired() {
    let now = Date()
    let archivedAt = now.addingTimeInterval(-8 * 24 * 60 * 60)
    XCTAssertTrue(RetentionPolicy.isExpired(archivedAt, now: now))
  }

  func testExactlySevenDaysIsExpired() {
    let now = Date()
    let archivedAt = now.addingTimeInterval(-7 * 24 * 60 * 60)
    XCTAssertTrue(RetentionPolicy.isExpired(archivedAt, now: now))
  }
}
