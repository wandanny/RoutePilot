import XCTest
import UIKit

final class ShareDraftUITests: XCTestCase {
  private let trackingId = "DUP-1001"

  func testSharedDraftPrefillsFormAndWarnsOnDuplicate() throws {
    let app = XCUIApplication()
    app.launch()
    XCTAssertTrue(app.buttons["Add stop"].waitForExistence(timeout: 20))

    open("routepilot://draft?address=12%20Jalan%20Kota&label=First%20draft&trackingId=\(trackingId)&source=share&rawText=first")
    let addressField = app.textFields["add-stop-address"]
    XCTAssertTrue(addressField.waitForExistence(timeout: 15))
    XCTAssertEqual(addressField.value as? String, "12 Jalan Kota")
    app.buttons["add-stop-save"].tap()
    let confirmation = app.alerts["RoutePilot"].buttons["OK"]
    if confirmation.waitForExistence(timeout: 10) {
      confirmation.tap()
    }

    open("routepilot://draft?address=No%209%20Jalan%20Taman&label=Second%20draft&trackingId=\(trackingId)&source=share&rawText=second")
    XCTAssertTrue(addressField.waitForExistence(timeout: 15))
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

  private func open(_ urlString: String) {
    guard let url = URL(string: urlString) else {
      XCTFail("Invalid URL: \(urlString)")
      return
    }
    let opened = expectation(description: "Opened \(urlString)")
    UIApplication.shared.open(url, options: [:]) { success in
      XCTAssertTrue(success, "Could not open \(urlString)")
      opened.fulfill()
    }
    wait(for: [opened], timeout: 10)
  }
}
