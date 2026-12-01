import XCTest

final class ShareDraftUITests: XCTestCase {
  private let trackingId = "DUP-1001"

  func testSharedDraftPrefillsFormAndWarnsOnDuplicate() {
    let app = XCUIApplication()
    app.launchEnvironment["RP_TEST_MODE"] = "1"
    app.launchEnvironment["RP_TEST_SEED_TRACKING_ID"] = trackingId
    app.launchEnvironment["RP_TEST_DRAFT_URL"] =
      "routepilot://draft?address=No%209%20Jalan%20Taman&label=Second%20draft&trackingId=\(trackingId)&source=share&rawText=second"
    app.launch()

    let addressField = app.textFields["add-stop-address"]
    XCTAssertTrue(addressField.waitForExistence(timeout: 60))
    XCTAssertEqual(addressField.value as? String, "No 9 Jalan Taman")
    XCTAssertEqual(app.textFields["add-stop-label"].value as? String, "Second draft")
    XCTAssertEqual(app.textFields["add-stop-tracking-id"].value as? String, trackingId)
    XCTAssertTrue(app.staticTexts["share-source-badge"].exists)

    let duplicate = app.alerts["Duplicate tracking ID"]
    XCTAssertTrue(duplicate.waitForExistence(timeout: 30))
    XCTAssertTrue(duplicate.buttons["Open existing"].exists)
    XCTAssertTrue(duplicate.buttons["Add anyway"].exists)
    XCTAssertTrue(duplicate.buttons["Skip"].exists)
  }
}
