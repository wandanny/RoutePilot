import XCTest
@testable import RoutePilot

private struct SampleStop: TrackingIdentifiable {
  let trackingId: String
}

final class DuplicateDetectionTests: XCTestCase {
  func testExactTrackingIdIsDuplicate() {
    let stops = [SampleStop(trackingId: "ABC123")]
    XCTAssertNotNil(DuplicateDetection.existing(for: "ABC123", in: stops))
  }

  func testBlankTrackingIdNeverMatches() {
    let stops = [SampleStop(trackingId: "   "), SampleStop(trackingId: "ABC123")]
    XCTAssertNil(DuplicateDetection.existing(for: "   ", in: stops))
    XCTAssertNil(DuplicateDetection.existing(for: "", in: stops))
    XCTAssertFalse(DuplicateDetection.isDuplicate("   ", matching: "   "))
  }

  func testComparisonIsExactAndCaseSensitive() {
    XCTAssertFalse(DuplicateDetection.isDuplicate("ABC123", matching: "abc123"))
    XCTAssertFalse(DuplicateDetection.isDuplicate("ABC123", matching: "ABC1234"))
    XCTAssertFalse(DuplicateDetection.isDuplicate("ABC", matching: "ABC123"))
  }

  func testCandidateIsTrimmedBeforeComparison() {
    let stops = [SampleStop(trackingId: "ABC123")]
    XCTAssertNotNil(DuplicateDetection.existing(for: "  ABC123 \n", in: stops))
  }
}
