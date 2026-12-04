import XCTest

final class FlowTests: XCTestCase {
    @MainActor func testEveryFilmIsVisibleAndOpens() {
        let app = XCUIApplication()
        app.launchArguments = ["-sample", "-AppleLanguages", "(en)", "-gridColumns", "0"]
        app.launch()
        let films = ["provia", "velvia", "astia", "classicChrome", "classicNeg", "nostalgicNeg", "golden",
                     "eterna", "fadedPrint", "bleachBypass", "acros", "monochrome", "hardMono", "sepia"]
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

    /// Every layout shows its photos and can be pinched larger.
    @MainActor func testEveryLayoutShowsPhotosAndZooms() {
        for (columns, portrait) in [0, 1, 2, 3].flatMap({ [($0, false), ($0, true)] }) {
            let app = XCUIApplication()
            app.launchArguments = ["-sample", "-AppleLanguages", "(en)", "-gridColumns", "\(columns)"]
            if portrait { app.launchArguments.append("-portrait") }
            app.launch()
            let cell = app.buttons[columns == 0 ? "film-velvia" : "film-original"]
            XCTAssertTrue(cell.waitForExistence(timeout: 20), "no photos with \(columns) columns")
            sleep(3)
            attach("columns-\(columns)-\(portrait ? "p" : "l")")
            let before = cell.frame
            XCTAssertTrue(cell.isHittable, "photo not visible with \(columns) columns: \(before)")
            app.windows.firstMatch.pinch(withScale: 2.5, velocity: 2)
            sleep(2)
            attach("columns-\(columns)-\(portrait ? "p" : "l")-zoomed")
            XCTAssertGreaterThan(cell.frame.width, before.width * 1.5,
                                 "no zoom with \(columns) columns: \(before) -> \(cell.frame)")
            app.terminate()
        }
    }

    /// Changing the layout from the menu keeps the photos on screen.
    @MainActor func testSwitchingLayoutsKeepsPhotos() {
        let app = XCUIApplication()
        app.launchArguments = ["-sample", "-AppleLanguages", "(en)"]
        app.launch()
        for (step, title) in ["Fit to screen", "2 columns", "1 column", "3 columns", "Fit to screen"].enumerated() {
            XCTAssertTrue(app.buttons["Grid size"].waitForExistence(timeout: 20))
            app.buttons["Grid size"].tap()
            app.buttons[title].firstMatch.tap()
            sleep(2)
            attach("switch-\(step)")
            let cell = app.buttons["film-velvia"]
            XCTAssertTrue(cell.exists && cell.isHittable, "no photos after choosing \(title)")
        }
    }

    @MainActor private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
