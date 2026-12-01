import XCTest

final class ShareDraftUITests: XCTestCase {
  private let trackingId = "DUP-1001"

  func testSharedDraftPrefillsFormAndWarnsOnDuplicate() {
    let app = XCUIApplication()
    launch(app, with: "routepilot://draft?address=12%20Jalan%20Kota&label=First%20draft&trackingId=\(trackingId)&source=share&rawText=first")

    let addressField = app.textFields["add-stop-address"]
    XCTAssertTrue(addressField.waitForExistence(timeout: 20))
    XCTAssertEqual(addressField.value as? String, "12 Jalan Kota")
    app.buttons["add-stop-save"].tap()
    let saved = app.alerts["RoutePilot"].buttons["OK"]
    if saved.waitForExistence(timeout: 5) { saved.tap() }
    app.terminate()

    launch(app, with: "routepilot://draft?address=No%209%20Jalan%20Taman&label=Second%20draft&trackingId=\(trackingId)&source=share&rawText=second")
    XCTAssertTrue(addressField.waitForExistence(timeout: 20))
    XCTAssertEqual(addressField.value as? String, "No 9 Jalan Taman")
    XCTAssertEqual(app.textFields["add-stop-label"].value as? String, "Second draft")
    XCTAssertEqual(app.textFields["add-stop-tracking-id"].value as? String, trackingId)
    XCTAssertTrue(app.staticTexts["share-source-badge"].exists)

    let duplicate = app.alerts["Duplicate tracking ID"]
    XCTAssertTrue(duplicate.waitForExistence(timeout: 15))
    XCTAssertTrue(duplicate.buttons["Open existing"].exists)
    XCTAssertTrue(duplicate.buttons["Add anyway"].exists)
    XCTAssertTrue(duplicate.buttons["Skip"].exists)
  }

  private func launch(_ app: XCUIApplication, with url: String) {
    app.launchEnvironment["RP_TEST_MODE"] = "1"
    app.launchEnvironment["RP_TEST_DRAFT_URL"] = url
    app.launch()
  }
}
