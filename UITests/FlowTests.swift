import XCTest

final class FlowTests: XCTestCase {
    @MainActor func testEveryFilmIsVisibleAndOpens() {
        let app = XCUIApplication()
        app.launchArguments = ["-sample", "-AppleLanguages", "(en)", "-gridColumns", "0"]
        app.launch()
        let films = ["provia", "velvia", "astia", "classicChrome", "realaAce", "proNegHi", "proNegStd",
                     "classicNeg", "nostalgicNeg", "eterna", "bleachBypass", "acros", "monochrome", "sepia"]
        XCTAssertTrue(app.buttons["film-provia"].waitForExistence(timeout: 20))
        for film in films {
            XCTAssertTrue(app.buttons["film-\(film)"].isHittable, "\(film) is not on screen")
        }
        app.buttons["film-velvia"].tap()
        XCTAssertTrue(app.navigationBars["Vivid"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["compare-original"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["compare-film"].waitForExistence(timeout: 10))
        app.buttons["compare-film"].tap()
        let image = app.images["Vivid"]
        XCTAssertTrue(image.waitForExistence(timeout: 10))
        image.swipeUp()
        XCTAssertTrue(app.buttons["Sharpness"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Save to Photos"].waitForExistence(timeout: 10))
        app.buttons["Close"].firstMatch.tap()
        app.buttons["Close"].firstMatch.tap()
        app.buttons["Next film"].tap()
        XCTAssertTrue(app.navigationBars["Soft"].waitForExistence(timeout: 5))
    }
}
