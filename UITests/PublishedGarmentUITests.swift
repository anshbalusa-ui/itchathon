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
