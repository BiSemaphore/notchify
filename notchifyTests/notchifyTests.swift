//
//  notchifyTests.swift
//  notchifyTests
//
//  Created by Shahid Raza on 11/03/26.
//

import XCTest
@testable import notchify

// The app target builds with `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, so the
// types under test (FileShelfStore, etc.) are @MainActor. Pin the tests to the main
// actor too, otherwise these objects get deallocated off the main actor and the
// back-deployed main-actor deinit shim (deployment target 14.0) crashes.
@MainActor
final class notchifyTests: XCTestCase {

    func testFileShelfDeduplicatesAndRemoves() throws {
        let suiteName = "nookflow.tests.shelf.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("Unable to create test UserDefaults suite")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let tempDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let tempFile = tempDir.appendingPathComponent("sample.txt")
        try "hello".write(to: tempFile, atomically: true, encoding: .utf8)

        let store = FileShelfStore(defaults: defaults, key: "nookflow.tests.shelf.entries")
        store.addFile(at: tempFile)
        store.addFile(at: tempFile)
        XCTAssertEqual(store.entries.count, 1, "Adding the same path twice should not duplicate it")

        let id = try XCTUnwrap(store.entries.first?.id)
        store.remove(id: id)
        XCTAssertTrue(store.entries.isEmpty)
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
