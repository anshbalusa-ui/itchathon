#if DEBUG
import UIKit
import XCTest

final class PreparedGarmentUITests: XCTestCase {
    @MainActor
    func testBundledPreparedGarmentControlsAndIdentity() throws {
        let app = XCUIApplication()
        app.launch()
        app.tabBars.buttons["Closet"].tap()
        let collectionLink = app.buttons["closet.publishedGarments"]
        XCTAssertTrue(collectionLink.waitForExistence(timeout: 10))
        collectionLink.tap()

        let fixtureButton = app.buttons["brandGarment.debugPreparedFixture"]
        XCTAssertTrue(fixtureButton.waitForExistence(timeout: 10))
        fixtureButton.tap()

        let fixtureItem = app.descendants(matching: .any)["brandGarment.item.40000000-0000-4000-8000-000000000011"].firstMatch
        XCTAssertTrue(fixtureItem.waitForExistence(timeout: 15), "The real bundled package should be admitted by the import store.")
        fixtureItem.tap()
        try verifyFixturePreview(in: app)


        app.buttons["Source and integrity"].tap()
        let preparedIdentity = app.staticTexts["brandGarment.preparedIdentity"]
        XCTAssertTrue(preparedIdentity.waitForExistence(timeout: 5))
        XCTAssertTrue(preparedIdentity.label.contains("Package SHA-256"))
        XCTAssertTrue(app.staticTexts["brandGarment.preparedSource"].label.contains("licensed-pattern-fixture"))
        XCTAssertTrue(app.staticTexts["brandGarment.sourceProvenance"].label.contains("CC0-1.0"))
        XCTAssertTrue(app.staticTexts["brandGarment.materialName"].exists)
        XCTAssertTrue(app.staticTexts["brandGarment.highShoulder"].label.contains("(0, 0, 0) m"))
        XCTAssertTrue(app.staticTexts["brandGarment.textureHash"].exists)
        XCTAssertTrue(app.staticTexts["brandGarment.sizeIdentity"].label.contains("Size ID"))
        XCTAssertTrue(app.staticTexts["brandGarment.publicationIdentity"].label.contains("Publication"))
    }

    @MainActor
    private func verifyFixturePreview(in app: XCUIApplication, sizeLabel: String = "Roomy", hasYellowMark: Bool = true) throws {
        let scene = app.descendants(matching: .any)["brandGarment.scene"]
        XCTAssertTrue(scene.waitForExistence(timeout: 10))
        XCTAssertEqual(scene.value as? String, "front")
        let sizeLine = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "· size ")).firstMatch
        XCTAssertTrue(sizeLine.waitForExistence(timeout: 5))
        XCTAssertTrue(sizeLine.label.contains("size \(sizeLabel)"))
        XCTAssertEqual(app.staticTexts["brandGarment.previewDisclaimer"].label, "Visual preview — physical fit not verified.")
        XCTAssertTrue(app.staticTexts["brandGarment.nonpersonal"].label.contains("authored nonpersonal reference"))
        XCTAssertTrue(app.staticTexts["brandGarment.personalCompatibility"].exists)

        let front = app.buttons["brandGarment.front"]
        let back = app.buttons["brandGarment.back"]
        let reset = app.buttons["brandGarment.reset"]
        XCTAssertTrue(front.exists && back.exists && reset.exists)
        back.tap()
        XCTAssertEqual(scene.value as? String, "back")
        front.tap()
        XCTAssertEqual(scene.value as? String, "front")
        back.tap()
        reset.tap()
        XCTAssertEqual(scene.value as? String, "front")

        let visibility = app.buttons["brandGarment.visibility"]
        XCTAssertEqual(visibility.value as? String, "visible")
        visibility.tap()
        XCTAssertEqual(visibility.value as? String, "hidden")
        visibility.tap()
        XCTAssertEqual(visibility.value as? String, "visible")
        func cropScene(_ screenshot: XCUIScreenshot) throws -> CGImage {
            let image = try XCTUnwrap(screenshot.image.cgImage)
            let scale = CGFloat(image.width) / app.frame.width
            let frame = scene.frame
            return try XCTUnwrap(image.cropping(to: CGRect(x: frame.minX * scale, y: frame.minY * scale,
                                                          width: frame.width * scale, height: frame.height * scale)))
        }
        let beforeGesture = app.screenshot()
        let sceneImage = try cropScene(beforeGesture)
        var rgba = [UInt8](repeating: 0, count: 96 * 96 * 4)
        try rgba.withUnsafeMutableBytes { bytes in
            let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: 96, height: 96, bitsPerComponent: 8,
                                                  bytesPerRow: 96 * 4, space: CGColorSpaceCreateDeviceRGB(),
                                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(sceneImage, in: CGRect(x: 0, y: 0, width: 96, height: 96))
        }
        var upperBadgePixels = 0
        var lowerBadgePixels = 0
        var upperYellowPixels = 0
        var lowerYellowPixels = 0
        for y in 0..<96 {
            for x in 0..<96 {
                let offset = (y * 96 + x) * 4
                let red = Int(rgba[offset]), green = Int(rgba[offset + 1]), blue = Int(rgba[offset + 2])
                if red > 155 && green > 35 && green < 150 && blue < 85 {
                    if y < 48 { upperBadgePixels += 1 } else { lowerBadgePixels += 1 }
                }
                if red > 180 && green > 130 && blue < 130 {
                    if y < 48 { upperYellowPixels += 1 } else { lowerYellowPixels += 1 }
                }
            }
        }
        XCTAssertGreaterThan(upperBadgePixels, 0, "The asymmetric orange badge must render in the upper half of the front garment.")
        XCTAssertGreaterThan(upperBadgePixels, lowerBadgePixels, "The OBJ/ImageIO V conversion must keep the badge above the garment midpoint.")
        if hasYellowMark {
            XCTAssertGreaterThan(upperYellowPixels, lowerYellowPixels, "The yellow mark must also appear above the garment midpoint.")
        }

        let initial = XCTAttachment(screenshot: beforeGesture)
        initial.name = "prepared-garment-before-camera-gesture"
        initial.lifetime = .keepAlways
        add(initial)
        let sceneCoordinate = scene.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        sceneCoordinate.press(forDuration: 0.1, thenDragTo: scene.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
        let afterOrbit = try cropScene(app.screenshot())
        XCTAssertNotEqual(UIImage(cgImage: sceneImage).pngData(), UIImage(cgImage: afterOrbit).pngData(),
                          "Dragging must change the rendered view, not just the control state.")
        scene.pinch(withScale: 1.3, velocity: 1)
        let afterGesture = app.screenshot()
        let rotated = XCTAttachment(screenshot: afterGesture)
        rotated.name = "prepared-garment-after-orbit-and-zoom"
        rotated.lifetime = .keepAlways
        add(rotated)
        let afterZoom = try cropScene(afterGesture)
        XCTAssertNotEqual(UIImage(cgImage: afterOrbit).pngData(), UIImage(cgImage: afterZoom).pngData(),
                          "Pinching must change the rendered view independently of orbit.")
    }

    @MainActor
    func testFilesImportsPreparedGarmentAndRefusesUnknownVersion() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let packageHash = environment["ONYOU_PREPARED_FILES_SHA256"],
              let publicationID = environment["ONYOU_PREPARED_FILES_ID"] else {
            throw XCTSkip("Stage the verified OBJ export and the two invalid replacements in the simulator Files provider.")
        }
        try verifyFilesImport(stem: "OnYou-MVP", invalidStem: "OnYou", title: "OBJ round-trip fixture tee",
                              sizeLabel: "Roomy", publicationID: publicationID, packageHash: packageHash)
    }

    @MainActor
    func testFilesImportsSewnTeeAndKeepsExactAsset() throws {
        guard let packageHash = ProcessInfo.processInfo.environment["ONYOU_SEWN_FILES_SHA256"] else {
            throw XCTSkip("Stage the sewn package and its two invalid replacements in the simulator Files provider.")
        }
        try verifyFilesImport(stem: "OnYou-Sewn-Tee", invalidStem: "OnYou-Sewn", title: "Digitally sewn CC0 tee",
                              sizeLabel: "Base", publicationID: "40000000-0000-4000-8000-000000000041", packageHash: packageHash)
    }

    @MainActor
    private func verifyFilesImport(stem: String, invalidStem: String, title: String, sizeLabel: String,
                                   publicationID: String, packageHash: String) throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-onyou-tryon-fixture"]
        let importButton = app.buttons["brandGarment.import"]
        let item = app.descendants(matching: .any)["brandGarment.item.\(publicationID.uppercased())"].firstMatch

        func openPublished() {
            app.tabBars.buttons["Closet"].tap()
            XCTAssertTrue(app.staticTexts["Fixture · Tide shirt"].waitForExistence(timeout: 10))
            app.buttons["closet.publishedGarments"].tap()
            XCTAssertTrue(importButton.waitForExistence(timeout: 8))
        }
        func select(_ stem: String) {
            importButton.tap()
            let file = app.cells.matching(NSPredicate(format: "identifier BEGINSWITH %@ OR label BEGINSWITH %@", stem + ".onyougarment", stem + ",")).firstMatch
            if !file.waitForExistence(timeout: 5) {
                let browse = app.tabBars.buttons["Browse"].firstMatch
                if browse.waitForExistence(timeout: 18), !file.exists {
                    if !browse.frame.isEmpty {
                        browse.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).tap()
                    } else if app.staticTexts["No Recents"].exists {
                        // On the iPhone 17 preview simulator the remote tab can
                        // have an empty accessibility frame despite being visible.
                        app.coordinate(withNormalizedOffset: CGVector(dx: 0.71, dy: 0.935)).tap()
                    }
                }
                let local = app.staticTexts["On My iPhone"].firstMatch
                if !file.exists && local.waitForExistence(timeout: 8) {
                    local.tap()
                }
            }
            XCTAssertTrue(file.wait(for: \.isHittable, toEqual: true, timeout: 15), "The Files provider must show \(stem).onyougarment.")
            file.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
            XCTAssertTrue(file.waitForNonExistence(timeout: 15))
        }

        app.launch()
        openPublished()
        XCTAssertFalse(item.exists, "The Files transfer must create a new publication, not open the Debug fixture.")
        select(stem)
        XCTAssertTrue(item.waitForExistence(timeout: 12))
        for (file, reason) in [("\(invalidStem)-invalid", "package version is not supported"),
                               ("\(invalidStem)-bad-texture", "texture is missing, damaged or unsupported")] {
            select(file)
            let rejection = app.alerts["Published garment"]
            XCTAssertTrue(rejection.waitForExistence(timeout: 10))
            XCTAssertTrue(rejection.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", reason)).firstMatch.exists)
            rejection.buttons["OK"].tap()
            XCTAssertTrue(item.exists)
        }
        app.terminate()
        app.launch()
        openPublished()
        item.tap()
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 10))
        try verifyFixturePreview(in: app, sizeLabel: sizeLabel, hasYellowMark: sizeLabel == "Roomy")
        app.buttons["brandGarment.back"].tap()
        let rear = XCTAttachment(screenshot: app.screenshot())
        rear.name = "converted-garment-back"
        rear.lifetime = .keepAlways
        add(rear)
        let visibility = app.buttons["brandGarment.visibility"]
        visibility.tap()
        let hidden = XCTAttachment(screenshot: app.screenshot())
        hidden.name = "converted-garment-hidden"
        hidden.lifetime = .keepAlways
        add(hidden)
        visibility.tap()
        if !app.buttons["Source and integrity"].isHittable { app.swipeUp(velocity: .slow) }
        app.buttons["Source and integrity"].tap()
        let identity = app.staticTexts["brandGarment.preparedIdentity"]
        XCTAssertTrue(identity.waitForExistence(timeout: 10))
        XCTAssertTrue(identity.label.contains(packageHash))
        XCTAssertTrue(app.staticTexts["brandGarment.sourceRevision"].label.contains("\(stem).onyougarment"))
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Fixture · Tide shirt"].waitForExistence(timeout: 8))
        app.tabBars.buttons["Body"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["body.scene"].waitForExistence(timeout: 8))
        app.terminate()
    }
}
#endif
