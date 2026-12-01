import XCTest
@testable import RoutePilot

final class MapsLinkParserTests: XCTestCase {
  func testGeoLinkWithCoordinates() {
    let draft = readyDraft("geo:3.5012,101.7623?q=12%20Jalan%20Kota")
    XCTAssertEqual(draft?.latitude ?? 0, 3.5012, accuracy: 0.0001)
    XCTAssertEqual(draft?.longitude ?? 0, 101.7623, accuracy: 0.0001)
    XCTAssertEqual(draft?.label, "12 Jalan Kota")
    XCTAssertEqual(draft?.address, "12 Jalan Kota")
    XCTAssertEqual(draft?.source, "geo")
  }

  func testCoordinateLikeDetection() {
    XCTAssertTrue(MapsLinkParser.isCoordinateLike("3.51,101.77"))
    XCTAssertFalse(MapsLinkParser.isCoordinateLike("No 12 Jalan Kota"))
  }

  func testGeoLinkWithAddressOnly() {
    let draft = readyDraft("geo:0,0?q=No%204%20Jalan%20Taman")
    XCTAssertNil(draft?.latitude)
    XCTAssertNil(draft?.longitude)
    XCTAssertEqual(draft?.address, "No 4 Jalan Taman")
    XCTAssertEqual(draft?.source, "geo")
  }

  func testDirectionsDestinationCoordinates() {
    let url = "https://www.google.com/maps/dir/?api=1&origin=3.50,101.70&destination=3.51%2C101.77&travelmode=driving"
    let draft = readyDraft(url)
    XCTAssertEqual(draft?.latitude ?? 0, 3.51, accuracy: 0.0001)
    XCTAssertEqual(draft?.longitude ?? 0, 101.77, accuracy: 0.0001)
    XCTAssertEqual(draft?.source, "share")
  }

  func testDirectionsDestinationAddress() {
    let draft = readyDraft("https://www.google.com/maps/dir/?api=1&destination=No%2012%20Jalan%20Kota")
    XCTAssertEqual(draft?.address, "No 12 Jalan Kota")
    XCTAssertNil(draft?.latitude)
  }

  func testDirectionsQueryFallback() {
    let draft = readyDraft("https://maps.google.com/maps?q=No%208%20Jalan%20Kota")
    XCTAssertEqual(draft?.address, "No 8 Jalan Kota")
  }

  func testShortLinkIsFlaggedForResolution() {
    guard case .needsResolution(let url, let rawText) = MapsLinkParser.parse("https://maps.app.goo.gl/AbCdEf") else {
      XCTFail("Expected needsResolution for a goo.gl short link")
      return
    }
    XCTAssertEqual(url, "https://maps.app.goo.gl/AbCdEf")
    XCTAssertEqual(rawText, "https://maps.app.goo.gl/AbCdEf")
  }

  func testPlainCoordinatePair() {
    let draft = readyDraft("3.5012, 101.7623")
    XCTAssertEqual(draft?.latitude ?? 0, 3.5012, accuracy: 0.0001)
    XCTAssertEqual(draft?.longitude ?? 0, 101.7623, accuracy: 0.0001)
  }

  func testRejectsTrackingNumberAlone() {
    guard case .failed(let reason, let rawText) = MapsLinkParser.parse("SPMYX065668704488") else {
      XCTFail("Expected a tracking number to be rejected")
      return
    }
    XCTAssertTrue(reason.contains("tracking"))
    XCTAssertEqual(rawText, "SPMYX065668704488")
  }

  func testRejectsArbitraryProse() {
    guard case .failed(let reason, _) = MapsLinkParser.parse("deliver to the shop behind the market") else {
      XCTFail("Expected arbitrary prose to be rejected")
      return
    }
    XCTAssertEqual(reason, "Only Google Maps links or coordinates are supported")
  }

  func testHandoffRoundTripCapsRawText() {
    var draft = StopDraft(
      address: "12 Jalan Kota",
      label: "Home",
      latitude: 3.5,
      longitude: 101.7,
      trackingId: "ABC123",
      source: "share",
      rawText: String(repeating: "x", count: 1200)
    )
    draft.failureReason = "That Maps link has no readable destination"
    guard let url = DraftHandoff.url(from: draft),
          let decoded = DraftHandoff.draft(from: url) else {
      XCTFail("Expected the handoff URL to round-trip")
      return
    }
    XCTAssertEqual(url.scheme, "routepilot")
    XCTAssertEqual(decoded.address, "12 Jalan Kota")
    XCTAssertEqual(decoded.label, "Home")
    XCTAssertEqual(decoded.latitude ?? 0, 3.5, accuracy: 0.0001)
    XCTAssertEqual(decoded.longitude ?? 0, 101.7, accuracy: 0.0001)
    XCTAssertEqual(decoded.trackingId, "ABC123")
    XCTAssertEqual(decoded.source, "share")
    XCTAssertEqual(decoded.failureReason, draft.failureReason)
    XCTAssertEqual(decoded.rawText.count, 1000)
  }

  private func readyDraft(
    _ text: String,
    file: StaticString = #filePath,
    line: UInt = #line
  ) -> StopDraft? {
    guard case .ready(let draft) = MapsLinkParser.parse(text) else {
      XCTFail("Expected ready result for \(text)", file: file, line: line)
      return nil
    }
    return draft
  }
}
