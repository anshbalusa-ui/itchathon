#if DEBUG
import XCTest

final class PublishedGarmentUITests: XCTestCase {
    private func expected(_ name: String) throws -> String {
        try XCTUnwrap(ProcessInfo.processInfo.environment[name], "Set \(name) to the identity from the transferred Studio fixture.")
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
            let revision = app.descendants(matching: .any)["brandGarment.sourceRevision"]
            XCTAssertTrue(revision.waitForExistence(timeout: 10))
            XCTAssertTrue(revision.label.contains(sourceName))
            XCTAssertTrue(revision.label.contains(revisionID))
            let publication = app.descendants(matching: .any)["brandGarment.publicationIdentity"]
            XCTAssertTrue(publication.label.contains(publicationID))
            XCTAssertTrue(publication.label.contains(productID))
            let size = app.descendants(matching: .any)["brandGarment.sizeIdentity"]
            XCTAssertTrue(size.label.contains(sizeID))
            XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", sizeLabel)).firstMatch.exists)
            let packageHash = app.descendants(matching: .any)["brandGarment.packageHash"]
            XCTAssertTrue(packageHash.label.contains(geometrySHA256))
            let surfaceHash = app.descendants(matching: .any)["brandGarment.surfaceHash"]
            XCTAssertTrue(surfaceHash.label.contains(surfaceSHA256))
            XCTAssertTrue(app.descendants(matching: .any)["brandGarment.scene"].exists)
            XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "authored nonpersonal reference")).firstMatch.exists)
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
}
#endif
