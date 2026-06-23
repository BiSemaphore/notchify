//
//  notchifyUITestsLaunchTests.swift
//  notchifyUITests
//
//  Created by Shahid Raza on 11/03/26.
//

import XCTest
import AppKit

final class notchifyUITestsLaunchTests: XCTestCase {

    override class var runsForEachTargetApplicationUIConfiguration: Bool {
        true
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
        terminateExistingNotchifyInstance()
    }

    @MainActor
    func testLaunch() throws {
        let app = XCUIApplication()
        app.launch()

        // Insert steps here to perform after app launch but before taking a screenshot,
        // such as logging into a test account or navigating somewhere in the app

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Launch Screen"
        attachment.lifetime = .keepAlways
        add(attachment)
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
