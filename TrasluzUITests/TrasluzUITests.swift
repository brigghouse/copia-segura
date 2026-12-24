import XCTest

final class TrasluzUITests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    /// La app arranca en la pestaña Inicio y tiene tres pestañas.
    @MainActor
    func testInicioVisible() {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.staticTexts["inicio.vacio"].waitForExistence(timeout: 30))
        XCTAssertEqual(app.tabBars.buttons.count, 3)
        XCTAssertTrue(app.tabBars.buttons.element(boundBy: 0).isSelected)
    }
}
