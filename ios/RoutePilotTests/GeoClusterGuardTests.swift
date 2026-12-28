import XCTest
@testable import RoutePilot

final class GeoClusterGuardTests: XCTestCase {
  func testFlagsOutliersFromTaipingCluster() {
    let points: [String: (Double, Double)] = [
      "1": (4.8352, 100.7312),
      "2": (4.8192, 100.7417),
      "3": (4.8101, 100.7436),
      "4": (4.8343, 100.7512),
      "5": (2.8788, 101.4954),
      "6": (2.4961, 102.4769),
    ]
    XCTAssertEqual(GeoClusterGuard.outlierIDs(points), ["5", "6"])
  }

  func testDoesNotApplyWithFewerThanThreeStops() {
    let points: [String: (Double, Double)] = ["1": (4.8352, 100.7312), "2": (2.8788, 101.4954)]
    XCTAssertTrue(GeoClusterGuard.outlierIDs(points).isEmpty)
  }
}
