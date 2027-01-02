import XCTest
@testable import RoutePilot

final class StopFeaturesTests: XCTestCase {
  private func stop(
    id: String,
    address: String = "",
    lat: Double? = nil,
    lon: Double? = nil,
    status: StopStatus = .pending,
    codAmount: Double = 0.0,
    completedAt: Date? = nil,
    zone: String = ""
  ) -> StopRecord {
    let stop = StopRecord(
      id: id, address: address, latitude: lat, longitude: lon, status: status
    )
    stop.codAmount = codAmount
    stop.completedAt = completedAt
    stop.zone = zone
    return stop
  }

  func testZoneAssignerGroupsByNeighbourhoodAndKeepsManualOverrides() {
    let stops = [
      stop(id: "1", address: "No 12, Jalan Kota, Taman Chin Hua, 34000 Taiping"),
      stop(id: "2", address: "No 8, Jalan Ayer, Taman Chin Hua, 34000 Taiping"),
      stop(id: "3", address: "No 3, Kampung Jelutong, 34000 Taiping"),
      stop(id: "4", address: "No 5, Taman Bukit Indah, 34000 Taiping", zone: "Q"),
    ]
    let zones = ZoneAssigner.assign(stops)
    XCTAssertEqual(zones["1"], "A")
    XCTAssertEqual(zones["2"], "A")
    XCTAssertEqual(zones["3"], "B")
    XCTAssertEqual(zones["4"], "Q")
  }

  func testEarningsIncludeTodayAndMonthCommissionPlusCod() {
    var components = DateComponents()
    components.year = 2027
    components.month = 1
    components.day = 3
    components.hour = 14
    let now = Calendar.current.date(from: components)!
    let yesterday = now.addingTimeInterval(-24 * 60 * 60)
    let stops = [
      stop(id: "1", status: .done, codAmount: 45.5, completedAt: now.addingTimeInterval(-60)),
      stop(id: "2", status: .done, codAmount: 12.0, completedAt: now.addingTimeInterval(-120)),
      stop(id: "3", status: .done, codAmount: 99.0, completedAt: yesterday),
      stop(id: "4", status: .pending, codAmount: 20.0),
    ]
    let summary = EarningsCalculator.summary(stops, ratePerParcel: 2.5, now: now)
    XCTAssertEqual(summary.todayDelivered, 2)
    XCTAssertEqual(summary.todayCommission, 5.0, accuracy: 0.001)
    XCTAssertEqual(summary.todayCod, 57.5, accuracy: 0.001)
    XCTAssertEqual(summary.monthCommission, 7.5, accuracy: 0.001)
    XCTAssertEqual(summary.monthCod, 156.5, accuracy: 0.001)
  }

  func testPinMatcherFindsNearbyStopOnlyWithinRadius() {
    let stops = [
      stop(id: "1", lat: 4.85, lon: 100.74),
      stop(id: "2", lat: 3.50, lon: 101.76),
    ]
    XCTAssertEqual(PinMatcher.nearestStop(stops, latitude: 4.8508, longitude: 100.7408)?.id, "1")
    XCTAssertEqual(PinMatcher.distanceMeters(4.85, 100.74, 4.85, 100.74), 0.0, accuracy: 0.001)
    XCTAssertNil(PinMatcher.nearestStop(stops, latitude: 4.9, longitude: 100.8))
  }
}
