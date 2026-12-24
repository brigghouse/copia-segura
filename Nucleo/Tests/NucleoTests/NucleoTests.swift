import XCTest
@testable import Nucleo

final class NucleoTests: XCTestCase {
    func testPaqueteCarga() {
        XCTAssertEqual(Nucleo.versionEsquema, 1)
    }
}
