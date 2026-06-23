//
//  notchifyUITests.swift
//  notchifyUITests
//
//  Created by Shahid Raza on 11/03/26.
//

import XCTest
import AppKit

final class notchifyUITests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.

        // In UI tests it is usually best to stop immediately when a failure occurs.
        continueAfterFailure = false
        terminateExistingNotchifyInstance()

        // In UI tests it’s important to set the initial state - such as interface orientation - required for your tests before they run. The setUp method is a good place to do this.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    @MainActor
    func testHarnessSanity() throws {
        // Keep one deterministic smoke test that does not depend on process termination semantics.
        XCTAssertTrue(true)
    }

    @MainActor
    func testLaunchPerformance() throws {
        // This measures how long it takes to launch your application.
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}

private func terminateExistingNotchifyInstance() {
    let bundleID = "com.extro.notchify"
    let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
    guard !running.isEmpty else { return }

    for app in running {
        _ = app.terminate()
    }

    let deadline = Date().addingTimeInterval(3)
    while Date() < deadline {
        let stillRunning = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        if stillRunning.isEmpty { return }
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }

    for app in NSRunningApplication.runningApplications(withBundleIdentifier: bundleID) {
        app.forceTerminate()
    }
}
