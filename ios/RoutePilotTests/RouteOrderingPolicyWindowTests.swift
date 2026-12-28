import XCTest
@testable import RoutePilot

final class RouteOrderingPolicyWindowTests: XCTestCase {
  private func makeStop(id: String, start: String = "", end: String = "", priority: Int = 0) -> StopRecord {
    return StopRecord(id: id, address: "Stop \(id)", priority: priority, windowStart: start, windowEnd: end)
  }

  func testPrioritisesHigherPriorityStopWithEqualTravel() {
    let matrix = [[0.0, 600.0, 600.0], [600.0, 0.0, 600.0], [600.0, 600.0, 0.0]]
    let stops = [makeStop(id: "1", priority: 3), makeStop(id: "2", priority: 0)]
    let order = RouteOrderingPolicy.reorderedIndicesWithWindows(
      matrix: matrix, stops: stops, locked: false, startMinute: 9 * 60
    )
    XCTAssertNotNil(order)
    XCTAssertTrue(order!.firstIndex(of: 1)! < order!.firstIndex(of: 2)!)
  }

  func testVisitsSoonClosingWindowFirst() {
    let matrix = [[0.0, 600.0, 600.0], [600.0, 0.0, 600.0], [600.0, 600.0, 0.0]]
    let stops = [makeStop(id: "1", start: "09:00", end: "09:05"), makeStop(id: "2", start: "09:30", end: "09:40")]
    let order = RouteOrderingPolicy.reorderedIndicesWithWindows(
      matrix: matrix, stops: stops, locked: false, startMinute: 9 * 60
    )
    XCTAssertNotNil(order)
    XCTAssertTrue(order!.firstIndex(of: 1)! < order!.firstIndex(of: 2)!)
  }

  func testRespectsLock() {
    XCTAssertNil(RouteOrderingPolicy.reorderedIndicesWithWindows(
      matrix: [], stops: [], locked: true, startMinute: 0
    ))
  }
}
