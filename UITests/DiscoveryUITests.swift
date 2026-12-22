#if DEBUG
import XCTest
import UIKit

@MainActor
final class DiscoveryUITests: XCTestCase {
    func testStudioFilesDiscoverInspectSaveUpdateWithdrawAndRelaunch() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let firstName = environment["ONYOU_DISCOVERY_FIRST_NAME"],
              let secondName = environment["ONYOU_DISCOVERY_SECOND_NAME"],
              let updatedName = environment["ONYOU_DISCOVERY_UPDATED_NAME"] else {
            throw XCTSkip("Stage actual Studio browser downloads and supply their product names.")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-onyou-tryon-fixture"]
        defer { app.terminate() }
        app.launch()
        openDiscover(app)
        capture(app, "discovery-00-empty")
        let empty = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ OR label == %@", "discover.empty", "A new way to discover"
        )).firstMatch
        XCTAssertTrue(empty.waitForExistence(timeout: 5), app.debugDescription)
        try select("Discovery-First", in: app)
        let product = app.staticTexts["discover.product"]
        XCTAssertTrue(product.waitForExistence(timeout: 15))
        XCTAssertEqual(product.label, firstName)
        let scene = app.descendants(matching: .any)["discover.scene"].firstMatch
        XCTAssertTrue(scene.waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["discover.reference"].firstMatch.exists)
        capture(app, "discovery-01-first-studio-publication")
        let original = try sceneBytes(app)
        let center = scene.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.5))
        center.press(forDuration: 0.1, thenDragTo: scene.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5)))
        let turned = try sceneBytes(app)
        XCTAssertNotEqual(original, turned)
        scene.pinch(withScale: 1.3, velocity: 1)
        XCTAssertNotEqual(turned, try sceneBytes(app))
        let camera = scene.value as? String
        app.buttons["discover.save"].tap()
        XCTAssertEqual(app.buttons["discover.save"].value as? String, "Saved")
        try select("Discovery-Second", in: app)
        XCTAssertEqual(product.label, firstName)
        let start = scene.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        start.press(forDuration: 0.1, thenDragTo: scene.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)))
        XCTAssertTrue(product.wait(for: \.label, toEqual: secondName, timeout: 10))
        XCTAssertEqual(scene.value as? String, camera, "Paging must preserve the same camera scale and direction.")
        capture(app, "discovery-02-distinct-studio-garment")
        XCTAssertNotEqual(turned, try sceneBytes(app))
        app.buttons["discover.previous"].tap()
        XCTAssertTrue(product.wait(for: \.label, toEqual: firstName, timeout: 10))
        XCTAssertEqual(scene.value as? String, camera)
        app.buttons["discover.back"].tap()
        capture(app, "discovery-03-back-inspection")
        app.buttons["discover.reset"].tap()
        XCTAssertEqual(try sceneBytes(app), original)
        app.buttons["discover.details"].tap()
        XCTAssertTrue(app.navigationBars["Product details"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts[firstName].exists)
        capture(app, "discovery-04-public-product-details")
        app.buttons["Done"].tap()

        for (name, reason) in [("Discovery-Bad-Hash", "failed its integrity checks"),
                               ("Discovery-Unsupported", "package version is not supported")] {
            try select(name, in: app)
            let error = app.alerts["Discovery"]
            XCTAssertTrue(error.waitForExistence(timeout: 10))
            XCTAssertTrue(error.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", reason)).firstMatch.exists)
            error.buttons["OK"].tap()
            XCTAssertEqual(product.label, firstName)
            XCTAssertEqual(app.buttons["discover.save"].value as? String, "Saved")
        }
        app.terminate()
        app.launch()
        openDiscover(app)
        app.segmentedControls.buttons["Saved"].tap()
        XCTAssertTrue(product.wait(for: \.label, toEqual: firstName, timeout: 10))
        XCTAssertEqual(app.buttons["discover.save"].value as? String, "Saved")
        capture(app, "discovery-05-saved-after-relaunch")
        app.segmentedControls.buttons["Explore"].tap()
        try select("Discovery-Update", in: app)
        XCTAssertTrue(product.wait(for: \.label, toEqual: updatedName, timeout: 10))
        XCTAssertEqual(app.buttons["discover.save"].value as? String, "Saved")
        try select("Discovery-Withdraw", in: app)
        XCTAssertTrue(product.wait(for: \.label, toEqual: secondName, timeout: 10))
        app.segmentedControls.buttons["Saved"].tap()
        XCTAssertTrue(app.staticTexts["Listing withdrawn"].waitForExistence(timeout: 8))
        XCTAssertTrue(scene.waitForNonExistence(timeout: 5), "A withdrawn listing must not expose a stale viewport.")
        capture(app, "discovery-06-withdrawn-saved-listing")
        app.terminate()
        app.launch()
        openDiscover(app)
        app.segmentedControls.buttons["Saved"].tap()
        XCTAssertTrue(app.staticTexts["Listing withdrawn"].waitForExistence(timeout: 8))
        app.segmentedControls.buttons["Explore"].tap()
        XCTAssertTrue(product.wait(for: \.label, toEqual: secondName, timeout: 10))
        app.tabBars.buttons["Body"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["body.scene"].waitForExistence(timeout: 10))

        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        openDiscover(app)
        XCTAssertTrue(product.wait(for: \.label, toEqual: secondName, timeout: 10))
        let cardScroll = app.scrollViews.firstMatch
        XCTAssertTrue(cardScroll.isHittable)
        let details = app.buttons["discover.details"]
        for _ in 0..<5 where !details.isHittable { cardScroll.swipeUp() }
        XCTAssertTrue(details.isHittable, "The largest text size must leave a scrollable path to product actions.")
        details.tap()
        XCTAssertTrue(app.navigationBars["Product details"].waitForExistence(timeout: 8))
    }

    func testDiscoverSwitchesBetweenExploreAndSaved() {
        let app = XCUIApplication()
        app.launch()
        defer { app.terminate() }
        openDiscover(app)
        XCTAssertTrue(app.buttons["discover.import"].exists)
        XCTAssertTrue(app.segmentedControls.buttons["Explore"].exists)
        XCTAssertTrue(app.segmentedControls.buttons["Saved"].exists)
        let saved = app.segmentedControls.buttons["Saved"]
        saved.tap()
        XCTAssertTrue(saved.isSelected)
        let explore = app.segmentedControls.buttons["Explore"]
        explore.tap()
        XCTAssertTrue(explore.isSelected)
    }

    private func openDiscover(_ app: XCUIApplication) {
        let tab = app.tabBars.buttons["Discover"]
        XCTAssertTrue(tab.waitForExistence(timeout: 15))
        tab.tap()
        XCTAssertTrue(app.buttons["discover.import"].waitForExistence(timeout: 10))
    }

    private func select(_ stem: String, in app: XCUIApplication) throws {
        app.buttons["discover.import"].tap()
        let file = app.cells.matching(NSPredicate(format: "identifier BEGINSWITH %@ OR label BEGINSWITH %@", stem + ".onyoudiscovery", stem + ",")).firstMatch
        if !file.waitForExistence(timeout: 5) {
            let browse = app.tabBars.buttons["Browse"].firstMatch
            if browse.waitForExistence(timeout: 12) && !file.exists {
                if !browse.frame.isEmpty { browse.tap() }
                else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.71, dy: 0.935)).tap() }
            }
            let local = app.staticTexts["On My iPhone"].firstMatch
            if !file.exists && local.waitForExistence(timeout: 5) { local.tap() }
        }
        XCTAssertTrue(file.waitForExistence(timeout: 10), "Stage the actual Studio download \(stem).onyoudiscovery in Files.")
        file.tap()
        XCTAssertTrue(file.waitForNonExistence(timeout: 15))
    }

    private func sceneBytes(_ app: XCUIApplication) throws -> Data {
        let scene = app.descendants(matching: .any)["discover.scene"].firstMatch
        XCTAssertTrue(scene.waitForExistence(timeout: 5))
        return try XCTUnwrap(scene.screenshot().image.pngData())
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }
}
#endif
