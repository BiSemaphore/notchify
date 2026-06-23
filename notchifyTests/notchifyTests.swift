//
//  notchifyTests.swift
//  notchifyTests
//
//  Created by Shahid Raza on 11/03/26.
//

import XCTest
@testable import notchify

final class notchifyTests: XCTestCase {

    func testOverlayStatePinnedPreventsCollapse() {
        var model = OverlayStateModel()

        model.handleHover(insideExpandZone: true, expandOnHover: true)
        XCTAssertTrue(model.isExpanded)

        model.setPinned(true)
        model.handleHover(insideExpandZone: false, expandOnHover: true)
        model.handleOutsideClick()

        XCTAssertTrue(model.isPinned)
        XCTAssertTrue(model.isExpanded)
    }

    func testFileShelfPersistsBetweenInstances() throws {
        let suiteName = "nookflow.tests.shelf.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("Unable to create test UserDefaults suite")
            return
        }

        let tempDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let tempFile = tempDir.appendingPathComponent("sample.txt")
        try "hello".write(to: tempFile, atomically: true, encoding: .utf8)

        let key = "nookflow.tests.shelf.entries"
        let writer = FileShelfStore(defaults: defaults, key: key)
        writer.addFile(at: tempFile)
        XCTAssertEqual(writer.entries.count, 1)

        let reader = FileShelfStore(defaults: defaults, key: key)
        XCTAssertEqual(reader.entries.count, 1)
        XCTAssertEqual(reader.entries.first?.path, tempFile.path)

        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: tempDir)
    }
}
