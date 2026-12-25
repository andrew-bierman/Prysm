//
//  PrysmUITestsLaunchTests.swift
//  PrysmUITests
//
//  Created by Andrew Bierman on 10/15/25.
//

import XCTest

final class PrysmUITestsLaunchTests: XCTestCase {

    override class var runsForEachTargetApplicationUIConfiguration: Bool {
        false
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testLaunch() throws {
        let app = XCUIApplication()
        // Keep test chats out of the user's saved conversation, and the reverse.
        app.launchArguments = ["-uiTestConversationStore", "memory"]
        app.launch()

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Launch Screen"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
