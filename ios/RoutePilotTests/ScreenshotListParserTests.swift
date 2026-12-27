import XCTest
@testable import RoutePilot

final class ScreenshotListParserTests: XCTestCase {
  func testParsesJsonArrayWithNullFields() {
    let raw = #"Here: [{"name":"Jack Lim","address":"Plot 92, Tupai","postcode":34000,"trackingId":null}]"#
    let rows = ScreenshotListParser.parse(raw)
    XCTAssertEqual(rows.count, 1)
    XCTAssertEqual(rows[0].name, "Jack Lim")
    XCTAssertEqual(rows[0].postcode, "34000")
    XCTAssertEqual(rows[0].trackingId, "")
  }

  func testParsesWrappedObject() {
    let raw = #"{"stops":[{"name":"Margaret","address":"225 Jalan 8","postcode":"34000"}]}"#
    let rows = ScreenshotListParser.parse(raw)
    XCTAssertEqual(rows.count, 1)
    XCTAssertEqual(rows[0].name, "Margaret")
  }

  func testRecognisesValidAwbs() {
    XCTAssertTrue(ScreenshotListParser.isValidAwb("SPXMY06702991163C"))
    XCTAssertTrue(ScreenshotListParser.isValidAwb("MY06836155404C"))
    XCTAssertFalse(ScreenshotListParser.isValidAwb(""))
    XCTAssertFalse(ScreenshotListParser.isValidAwb("Taman Assam Maju"))
  }

  func testIgnoresEmptyRowsAndPlainText() {
    XCTAssertEqual(ScreenshotListParser.parse(#"[{"name":null,"address":null}]"#).count, 0)
    XCTAssertEqual(ScreenshotListParser.parse("No stops found").count, 0)
  }
}
