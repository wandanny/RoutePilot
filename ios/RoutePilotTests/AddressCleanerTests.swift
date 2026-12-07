import XCTest
@testable import RoutePilot

final class AddressCleanerTests: XCTestCase {
  func testStripsAwbAndSectionHeaders() {
    let dirty = "No. 5, Lorong 8, Taman Kota Barat, SPXMY06141614199B, Buyer Details (FWD), 34000"
    XCTAssertEqual(AddressCleaner.clean(dirty, recipientPostcode: "34000"), "No. 5, Lorong 8, Taman Kota Barat, 34000")
  }

  func testKeepsRecipientPostcodeAndLotNumber() {
    let dirty = "Lot 14210, Jalan Perusahaan 6, Asam Kumbang, 34600, Postcode: 42500"
    XCTAssertEqual(AddressCleaner.clean(dirty, recipientPostcode: "34600"), "Lot 14210, Jalan Perusahaan 6, Asam Kumbang, 34600")
  }

  func testRemovesSenderPostcode() {
    let dirty = "225, Jalan 8, Taman Sentosa, Tupai, 34000, 41050"
    XCTAssertEqual(AddressCleaner.clean(dirty, recipientPostcode: "34000"), "225, Jalan 8, Taman Sentosa, Tupai, 34000")
  }
}
