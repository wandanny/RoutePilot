import XCTest
@testable import RoutePilot

final class ReadingOrderTests: XCTestCase {
  func testModeIsOneOfTheTwoSupportedValues() {
    let mode = ReadingOrder.mode
    XCTAssertTrue(mode == ReadingOrder.onDevice || mode == ReadingOrder.ai)
  }

  func testAIModeUsesCloudFirst() {
    XCTAssertTrue(ReadingOrder.useCloudFirst(ReadingOrder.ai))
  }

  func testOnDeviceModeDoesNotUseCloudFirst() {
    XCTAssertFalse(ReadingOrder.useCloudFirst(ReadingOrder.onDevice))
  }

  func testUnknownModeDoesNotUseCloudFirst() {
    XCTAssertFalse(ReadingOrder.useCloudFirst("something-else"))
  }
}
