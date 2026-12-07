#if DEBUG
import XCTest

final class PublishedGarmentUITests: XCTestCase {
    private func expected(_ name: String) throws -> String {
        guard let value = ProcessInfo.processInfo.environment[name], !value.isEmpty else {
            throw XCTSkip("Provide \(name) from an actual Studio download and stage that file before running the transfer UI journey.")
        }
        return value
    }

    @MainActor
    func testTransferredPublishedPackageOpensAndReopensVerifiedAsset() throws {
        let publicationID = try expected("ONYOU_EXPECTED_PUBLICATION_ID").uppercased()
        let productID = try expected("ONYOU_EXPECTED_PRODUCT_ID").uppercased()
        let revisionID = try expected("ONYOU_EXPECTED_REVISION_ID").uppercased()
        let sizeID = try expected("ONYOU_EXPECTED_SIZE_ID").uppercased()
        let sizeLabel = try expected("ONYOU_EXPECTED_SIZE_LABEL")
        let geometrySHA256 = try expected("ONYOU_EXPECTED_GEOMETRY_SHA256").lowercased()
        let surfaceSHA256 = try expected("ONYOU_EXPECTED_SURFACE_SHA256").lowercased()
        let sourceName = "published-garment-v1.onyougarment"
        let app = XCUIApplication()

        func openCollection() {
            app.tabBars.buttons["Closet"].tap()
            app.buttons["closet.publishedGarments"].tap()
            XCTAssertTrue(app.navigationBars["Published garments"].waitForExistence(timeout: 5))
        }

        func openAndAssertImportedDetail() {
            let item = app.descendants(matching: .any)["brandGarment.item.\(publicationID)"]
            XCTAssertTrue(item.waitForExistence(timeout: 10), "The transferred package must be admitted into the real closet.")
            item.tap()
            let preview = app.descendants(matching: .any)["brandGarment.scene"]
            XCTAssertTrue(preview.waitForExistence(timeout: 10))
            print("Published scene frame: \(preview.frame)")
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = "Actual imported garment \(publicationID)"
            screenshot.lifetime = .keepAlways
            add(screenshot)
            app.buttons["Source and integrity"].tap()
            let revision = app.descendants(matching: .any)["brandGarment.sourceRevision"]
            XCTAssertTrue(revision.waitForExistence(timeout: 10))
            XCTAssertTrue(revision.label.contains(sourceName))
            XCTAssertTrue(revision.label.contains(revisionID))
            let publication = app.descendants(matching: .any)["brandGarment.publicationIdentity"]
            XCTAssertTrue(publication.label.contains(publicationID))
            XCTAssertTrue(publication.label.contains(productID))
            let size = app.descendants(matching: .any)["brandGarment.sizeIdentity"]
            XCTAssertTrue(size.label.contains(sizeID))
            XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "size \(sizeLabel)")).firstMatch.exists)
            let packageHash = app.descendants(matching: .any)["brandGarment.packageHash"]
            XCTAssertTrue(packageHash.label.contains(geometrySHA256))
            let surfaceHash = app.descendants(matching: .any)["brandGarment.surfaceHash"]
            XCTAssertTrue(surfaceHash.label.contains(surfaceSHA256))
            XCTAssertTrue(app.descendants(matching: .any)["brandGarment.scene"].exists)
            XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "authored nonpersonal reference")).firstMatch.exists)
            let referenceSurfaces = app.descendants(matching: .any)["brandGarment.referenceSurfaces"]
            XCTAssertTrue(referenceSurfaces.exists)
            XCTAssertTrue(referenceSurfaces.label.contains("Body surface SHA-256"))
            XCTAssertTrue(referenceSurfaces.label.contains("base garment surface SHA-256"))
        }

        app.launch()
        openCollection()
        app.buttons["brandGarment.debugTransfer"].tap()
        openAndAssertImportedDetail()

        app.terminate()
        app.launch()
        openCollection()
        openAndAssertImportedDetail()
    }

    @MainActor
    func testFilesPickerCancelImportDuplicateInvalidAndRevisedPublication() throws {
        continueAfterFailure = false
        let firstID = try expected("ONYOU_EXPECTED_PUBLICATION_ID").uppercased()
        let secondID = try expected("ONYOU_EXPECTED_REVISED_PUBLICATION_ID").uppercased()
        let firstRevision = try expected("ONYOU_EXPECTED_REVISION_ID").uppercased()
        let secondRevision = try expected("ONYOU_EXPECTED_REVISED_REVISION_ID").uppercased()
        let revisionHashes = [try expected("ONYOU_EXPECTED_GEOMETRY_SHA256"),
                              try expected("ONYOU_EXPECTED_REVISED_GEOMETRY_SHA256")]
        let productID = try expected("ONYOU_EXPECTED_PRODUCT_ID").uppercased()
        let sizeID = try expected("ONYOU_EXPECTED_SIZE_ID").uppercased()
        let surfaceHashes = [try expected("ONYOU_EXPECTED_SURFACE_SHA256"),
                             try expected("ONYOU_EXPECTED_REVISED_SURFACE_SHA256")]
        let app = XCUIApplication()
        app.launchArguments = ["-onyou-tryon-fixture"]
        let importButton = app.buttons["brandGarment.import"]
        let cancel = app.buttons.matching(NSPredicate(format: "identifier == 'Cancel' OR label == 'Cancel' OR label == 'Close'")).firstMatch

        func openPublished() {
            app.tabBars.buttons["Closet"].tap()
            XCTAssertTrue(app.staticTexts["Fixture · Tide shirt"].waitForExistence(timeout: 10))
            app.buttons["closet.publishedGarments"].tap()
            XCTAssertTrue(importButton.waitForExistence(timeout: 8))
        }
        func importFromProvider(_ stem: String) {
            importButton.tap()
            XCTAssertTrue(cancel.waitForExistence(timeout: 8), "The system picker must be open.")
            let filename = stem + ".onyougarment"
            let file = app.cells.matching(NSPredicate(format: "identifier BEGINSWITH %@ OR label BEGINSWITH %@", filename, stem + ",")).firstMatch
            if !file.exists {
                let browse = app.tabBars.buttons["Browse"].firstMatch
                if browse.exists { browse.tap() }
                let local = app.staticTexts["On My iPhone"].firstMatch
                if !file.exists && local.exists && local.isHittable { local.tap() }
            }
            XCTAssertTrue(file.wait(for: \.isHittable, toEqual: true, timeout: 10), "Select \(filename) in the system Files provider.")
            file.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
            XCTAssertTrue(cancel.waitForNonExistence(timeout: 10), "Selecting \(filename) must dismiss the system picker.")
            XCTAssertTrue(importButton.waitForExistence(timeout: 8))
        }
        func row(_ id: String) -> XCUIElement { app.descendants(matching: .any)["brandGarment.item.\(id)"].firstMatch }
        func verify(_ id: String, revision: String, at index: Int) {
            XCTAssertTrue(row(id).waitForExistence(timeout: 10))
            row(id).tap()
            let preview = app.descendants(matching: .any)["brandGarment.scene"]
            XCTAssertTrue(preview.waitForExistence(timeout: 10))
            XCTAssertTrue(app.staticTexts["brandGarment.personalCompatibility"].exists)
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = "Files-imported authored preview \(id)"
            image.lifetime = .keepAlways
            add(image)
            let disclosure = app.buttons["Source and integrity"]
            if !disclosure.isHittable { app.swipeUp(velocity: .slow) }
            disclosure.tap()
            let source = app.descendants(matching: .any)["brandGarment.sourceRevision"]
            XCTAssertTrue(source.waitForExistence(timeout: 8))
            XCTAssertTrue(source.label.contains(revision))
            XCTAssertTrue(app.descendants(matching: .any)["brandGarment.publicationIdentity"].label.contains(productID))
            XCTAssertTrue(app.descendants(matching: .any)["brandGarment.sizeIdentity"].label.contains(sizeID))
            XCTAssertTrue(app.descendants(matching: .any)["brandGarment.packageHash"].label.contains(revisionHashes[index]))
            XCTAssertTrue(app.descendants(matching: .any)["brandGarment.surfaceHash"].label.contains(surfaceHashes[index]))
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(importButton.waitForExistence(timeout: 8))
        }

        app.launch()
        let body = app.descendants(matching: .any)["body.scene"]
        XCTAssertTrue(body.waitForExistence(timeout: 20))
        openPublished()
        importButton.tap()
        XCTAssertTrue(cancel.waitForExistence(timeout: 8))
        cancel.tap()
        XCTAssertTrue(importButton.wait(for: \.isHittable, toEqual: true, timeout: 8))
        XCTAssertFalse(app.alerts["Published garment"].exists)
        XCTAssertFalse(row(firstID).exists, "Run against a fresh publication store.")

        importFromProvider("OnYou-01")
        XCTAssertTrue(row(firstID).waitForExistence(timeout: 10))
        importFromProvider("OnYou-01")
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "brandGarment.item.\(firstID)").count, 1)
        importFromProvider("OnYou-bad")
        let error = app.alerts["Published garment"]
        XCTAssertTrue(error.waitForExistence(timeout: 8))
        error.buttons["OK"].tap()
        XCTAssertTrue(row(firstID).exists)
        XCTAssertFalse(row(secondID).exists)
        importFromProvider("OnYou-02")
        verify(firstID, revision: firstRevision, at: 0)
        verify(secondID, revision: secondRevision, at: 1)
        app.navigationBars.buttons.firstMatch.tap()
        app.tabBars.buttons["Body"].tap()
        XCTAssertTrue(body.waitForExistence(timeout: 10), "Import must preserve the existing isolated avatar.")

        app.terminate()
        app.launch()
        openPublished()
        XCTAssertTrue(row(firstID).waitForExistence(timeout: 8))
        XCTAssertTrue(row(secondID).exists)
    }

    @MainActor
    func testInvalidTransferredReplacementPreservesEarlierImportedGarment() throws {
        let publicationID = try expected("ONYOU_EXPECTED_PUBLICATION_ID").uppercased()
        let revisionID = try expected("ONYOU_EXPECTED_REVISION_ID").uppercased()
        let geometrySHA256 = try expected("ONYOU_EXPECTED_GEOMETRY_SHA256").lowercased()
        let app = XCUIApplication()
        app.launch()
        app.tabBars.buttons["Closet"].tap()
        app.buttons["closet.publishedGarments"].tap()
        let original = app.descendants(matching: .any)["brandGarment.item.\(publicationID)"]
        XCTAssertTrue(original.waitForExistence(timeout: 10))
        app.buttons["brandGarment.debugTransfer"].tap()
        let error = app.alerts["Published garment"]
        XCTAssertTrue(error.waitForExistence(timeout: 10), "The deliberately corrupted transferred package must fail admission.")
        error.buttons["OK"].tap()
        XCTAssertTrue(original.exists)
        original.tap()
        app.buttons["Source and integrity"].tap()
        let revision = app.descendants(matching: .any)["brandGarment.sourceRevision"]
        XCTAssertTrue(revision.waitForExistence(timeout: 10))
        XCTAssertTrue(revision.label.contains(revisionID))
        XCTAssertTrue(app.descendants(matching: .any)["brandGarment.packageHash"].label.contains(geometrySHA256))
        XCTAssertTrue(app.descendants(matching: .any)["brandGarment.scene"].exists)
    }
}
#endif
