import XCTest

final class ReadingOrderUITests: XCTestCase {
  func testReadingOrderPickerIsAvailableInAISettings() {
    let app = XCUIApplication()
    app.launchEnvironment["RP_TEST_MODE"] = "1"
    app.launch()

    XCTAssertTrue(app.buttons["Route options"].waitForExistence(timeout: 20))
    app.buttons["Route options"].tap()
    XCTAssertTrue(app.buttons["AI settings"].waitForExistence(timeout: 10))
    app.buttons["AI settings"].tap()
    XCTAssertTrue(app.staticTexts["Reading order"].waitForExistence(timeout: 10))
  }
}
