//
//  notchifyTests.swift
//  notchifyTests
//
//  Created by Shahid Raza on 11/03/26.
//

import XCTest
import AppKit
import Carbon.HIToolbox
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

    // MARK: - Notch overlay click pass-through

    /// The collapsed overlay must swallow clicks only on the notch footprint and let
    /// every other click (menu bar beside the notch, tabs below it) fall through.
    func testPassthroughHitTestOnlyCapturesInteractiveRect() {
        let container = PassthroughContentView(frame: NSRect(x: 0, y: 0, width: 200, height: 80))
        let child = NSView(frame: container.bounds)
        child.autoresizingMask = [.width, .height]
        container.addSubview(child)

        // Host in a borderless window so `convert(_:from: nil)` maps window→view 1:1.
        let window = NSWindow(contentRect: container.frame,
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = container

        // Notch footprint: 80pt wide, centered, in the top 24pt band (non-flipped).
        container.interactiveRect = NSRect(x: 60, y: 56, width: 80, height: 24)
        container.passesThroughClicks = true

        // On the notch → captured (returns the hosted view).
        XCTAssertNotNil(container.hitTest(NSPoint(x: 100, y: 70)),
                        "Clicks on the notch itself should be captured")
        // Below the notch band (over the tabs) → passes through.
        XCTAssertNil(container.hitTest(NSPoint(x: 100, y: 20)),
                     "Clicks below the notch should fall through")
        // Beside the notch in the top band (menu bar) → passes through.
        XCTAssertNil(container.hitTest(NSPoint(x: 10, y: 70)),
                     "Clicks in the menu bar beside the notch should fall through")

        // When expanded (not passing through), the whole card is interactive again.
        container.passesThroughClicks = false
        XCTAssertNotNil(container.hitTest(NSPoint(x: 100, y: 20)),
                        "While expanded every point should be interactive")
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

    // MARK: - Format transforms

    func testPrettyJSONExpandsAndSortsKeys() throws {
        let out = try TextFormat.prettyJSON("{\"b\":1,\"a\":2}")
        XCTAssertTrue(out.contains("\n"), "Pretty output should be multi-line")
        let a = try XCTUnwrap(out.range(of: "\"a\""))
        let b = try XCTUnwrap(out.range(of: "\"b\""))
        XCTAssertTrue(a.lowerBound < b.lowerBound, "Keys should be sorted")
    }

    func testMinifyJSONRemovesWhitespace() throws {
        let out = try TextFormat.minifyJSON("{\n  \"a\" : 1\n}")
        XCTAssertEqual(out, "{\"a\":1}")
    }

    func testPrettyJSONThrowsReadableErrorOnInvalidInput() {
        XCTAssertThrowsError(try TextFormat.prettyJSON("{not json")) { error in
            XCTAssertEqual((error as? TextFormat.FormatError)?.message, "Invalid JSON")
        }
    }

    func testBase64RoundTrips() throws {
        let encoded = TextFormat.base64Encode("hello world")
        XCTAssertEqual(encoded, "aGVsbG8gd29ybGQ=")
        XCTAssertEqual(try TextFormat.base64Decode(encoded), "hello world")
    }

    func testBase64DecodeRejectsGarbage() {
        XCTAssertThrowsError(try TextFormat.base64Decode("!!!! not base64"))
    }

    func testURLEncodesQuerySubDelimiters() throws {
        // Component encoding: & = + / and space must be percent-encoded, not left
        // literal (the `.urlQueryAllowed` bug). Mirrors JS encodeURIComponent.
        let encoded = TextFormat.urlEncode("a b&c=d")
        XCTAssertEqual(encoded, "a%20b%26c%3Dd")
        XCTAssertEqual(try TextFormat.urlDecode(encoded), "a b&c=d")
    }

    // MARK: - Hotkey mapping

    func testCarbonModifiersFromCocoaFlags() {
        let mask = HotKey.carbonModifiers(from: [.command, .option])
        XCTAssertEqual(mask, cmdKey | optionKey)
    }

    func testHotKeyDisplayStringMatchesDefault() {
        XCTAssertEqual(HotKey.displayString(keyCode: kVK_ANSI_N,
                                            modifiers: optionKey | cmdKey), "⌥⌘N")
    }
}
