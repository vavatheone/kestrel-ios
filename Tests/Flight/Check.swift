import XCTest

@MainActor final class UI: XCTestCase {
    func open(_ args: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = args
        app.launch()
        // Active states intentionally hide Settings. Wait for the relevant
        // view rather than requiring a hidden control in their AX tree.
        if !args.contains("--test-preview") {
            XCTAssertTrue(app.buttons["flight.settings"].firstMatch.waitForExistence(timeout: 12))
        }
        return app
    }
    @discardableResult
    func button(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        let element = app.buttons[name].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 6), name)
        for _ in 0..<6 where !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.isHittable && element.isEnabled, name)
        return element
    }
    func visible(_ app: XCUIApplication, _ text: String, _ why: String = "") {
        XCTAssertTrue(app.staticTexts[text].firstMatch.waitForExistence(timeout: 8), why.isEmpty ? text : why)
    }
    func capture(_ app: XCUIApplication, _ name: String) {
        let image = XCTAttachment(data: app.screenshot().pngRepresentation, uniformTypeIdentifier: "public.png")
        image.name = "flight-" + name
        image.lifetime = .keepAlways
        add(image)
    }
    /// Coming back during a call is for answering. Only Stop ends it.
    func testAnsweringDuringCall() {
        let app = open("--test-paired", "--test-signed-in", "--test-preview", "asking")
        visible(app, "Allow this step?")
        XCTAssertTrue(app.staticTexts["flight.ask"].label.contains("Send “Running ten minutes late” to Sam"))
        button(app, "flight.deny")
        button(app, "flight.stop")
        capture(app, "asking")
        button(app, "flight.allow").tap()
        visible(app, "You said yes.")
        button(app, "flight.stop")
        app.terminate()

        let talk = open("--test-paired", "--test-signed-in", "--test-preview", "question")
        defer { talk.terminate() }
        XCTAssertTrue(talk.staticTexts["flight.said"].waitForExistence(timeout: 8))
        XCTAssertTrue(talk.staticTexts["flight.said"].label.hasSuffix("Which one should I book?"))
        let field = talk.descendants(matching: .any)["flight.reply"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 6))
        XCTAssertFalse(talk.buttons["flight.send"].isEnabled)
        capture(talk, "question")
        field.tap()
        field.typeText("The later one")
        button(talk, "flight.send").tap()
        visible(talk, "You wrote: The later one")
        button(talk, "flight.stop").tap()
        button(talk, "flight.start")
    }

    /// A newer Kestrel is offered between calls, explained, and put away.
    func testNewVersion() {
        let app = open("--test-paired", "--test-signed-in", "--test-preview", "update")
        defer { app.terminate() }
        let banner = button(app, "flight.update")
        XCTAssertTrue(banner.label.contains("Kestrel 1.0 alpha 5 is out"))
        button(app, "flight.start")
        capture(app, "update")
        banner.tap()
        XCTAssertTrue(app.buttons["update.done"].waitForExistence(timeout: 6))
        button(app, "update.share")
        capture(app, "update-page")
        button(app, "update.done").tap()
        button(app, "flight.update.dismiss").tap()
        XCTAssertTrue(app.buttons["flight.update"].waitForNonExistence(timeout: 6))
        // Settings still knows.
        button(app, "flight.settings").tap()
        button(app, "flight.settings.update")
        capture(app, "update-settings")
    }

    func testPairingRecovery() {
        let app=open("--test-paired","--test-signed-in","--test-repair","--test-missing")
        defer {app.terminate()}
        // The check runs by itself when setup isn't finished.
        visible(app,"Pair this iPhone again")
        button(app,"flight.repair")
        capture(app,"reconnect")
        button(app,"flight.repair").tap()
        visible(app,"Controls verified")
        button(app,"flight.finish")
        XCTAssertFalse(app.buttons["flight.start"].exists)
    }
    /// A failure names itself, says what to do and offers a private report.
    func testFaultExplainsItself() {
        let app=open("--test-paired","--test-signed-in","--test-not-found")
        defer {app.terminate()}
        button(app,"flight.settings").tap()
        button(app,"flight.guide").tap()
        button(app,"flight.verify").tap()
        visible(app,"Controls aren’t running")
        XCTAssertTrue(app.descendants(matching:.any).matching(NSPredicate(format:"label BEGINSWITH %@","Step 1. Check that Developer Mode is on")).firstMatch.waitForExistence(timeout:6))
        let details=button(app,"flight.fault.details")
        XCTAssertTrue(details.label.contains("MD-31"))
        XCTAssertGreaterThanOrEqual(details.frame.height,44)
        capture(app,"fault")
        details.tap()
        let report=app.staticTexts["flight.fault.report"].firstMatch
        XCTAssertTrue(report.waitForExistence(timeout:6))
        XCTAssertTrue(report.label.contains("greeting no-answer port 49152"))
        XCTAssertTrue(app.buttons["flight.fault.guide"].exists || app.links["flight.fault.guide"].exists)
        button(app,"flight.fault.share")
        button(app,"flight.fault.copy").tap()
        XCTAssertTrue(app.buttons["Copied"].firstMatch.waitForExistence(timeout:4))
        capture(app,"report")
        button(app,"flight.fault.done").tap()
        button(app,"flight.verify").tap()
        visible(app,"Controls verified")
        XCTAssertFalse(app.buttons["flight.fault.details"].exists)
    }
    func testGuestPairingAndAccountEntry() {
        let app = open("--test-first-provider")
        defer { app.terminate() }
        visible(app,"Your iPhone, by voice")
        XCTAssertFalse(app.buttons["flight.start"].exists)
        button(app,"flight.pair")
        capture(app,"guest")
        button(app,"flight.settings").tap()
        button(app,"flight.help").tap()
        button(app,"help.done")
        capture(app,"help")
        button(app,"help.done").tap()
        button(app,"flight.done").tap()
        button(app,"flight.pair").tap()
        visible(app,"Controls verified")
        button(app,"flight.connect")
        visible(app,"Connect an AI you already pay for.")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format:"label CONTAINS %@","Independent app.")).firstMatch.exists)
        XCTAssertFalse(app.buttons["test.closeLogin"].exists)
        capture(app,"connect")
        // Every other service is one tap away.
        button(app,"flight.connect.other").tap()
        button(app,"provider.mac")
        button(app,"provider.chatGPT").tap()
        button(app,"provider.signin").tap()
        button(app,"test.closeLogin").tap()
        // The computer comes first, and setup says where its code is.
        button(app,"flight.connect").tap()
        visible(app,"2. Choose Show code")
        capture(app,"computer")
        button(app,"link.close").tap()
        button(app,"flight.connect")
        XCTAssertFalse(app.buttons["flight.start"].exists)
    }
    func testKeyboardChoice() {
        let app = open("--test-paired", "--test-signed-in")
        button(app, "flight.settings").tap()
        button(app, "flight.keyboard").tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Turkish")
        button(app, "Turkish Q (PC)")
        capture(app, "keyboard-search")
        button(app, "Turkish Q (PC)").tap()
        XCTAssertTrue(button(app, "flight.keyboard").label.contains("Turkish Q (PC)"))
        button(app, "flight.keyboard").tap()
        button(app, "On-screen keyboard").tap()
        XCTAssertTrue(button(app, "flight.keyboard").label.contains("On-screen keyboard"))
    }

    /// A key that is refused, one that is saved, and the service in use.
    func testChoosingAProvider() {
        let app = open("--test-paired", "--test-signed-in")
        button(app, "flight.settings").tap()
        button(app, "settings.brain").tap()
        capture(app, "providers")
        button(app, "provider.claude").tap()
        let key = app.secureTextFields["provider.key"].firstMatch
        XCTAssertTrue(key.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["provider.use"].exists)
        key.tap()
        key.typeText("wrong")
        button(app, "provider.save").tap()
        visible(app, "That isn’t a key.")
        key.tap()
        key.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 5) + "test-key")
        button(app, "provider.save").tap()
        visible(app, "Saved.")
        button(app, "provider.use").tap()
        button(app, "provider.test").tap()
        visible(app, "Works. First step after 1.2 seconds.")
        capture(app, "provider")
        app.navigationBars["Claude API"].buttons.firstMatch.tap()
        button(app, "ai.done").tap()
        visible(app, "Plans with Claude API")
    }
    /// Which sign-in on the Mac answers, and that a pick stays.
    func testChoosingAMacAccount() {
        let app = open("--test-paired", "--test-signed-in")
        button(app, "flight.settings").tap()
        button(app, "settings.brain").tap()
        button(app, "provider.mac").tap()
        let key = app.secureTextFields["provider.key"].firstMatch
        XCTAssertTrue(key.waitForExistence(timeout: 5))
        key.tap()
        key.typeText("test-key")
        button(app, "provider.save").tap()
        visible(app, "Saved.")
        button(app, "provider.use").tap()
        app.navigationBars["Your computer"].buttons.firstMatch.tap()
        button(app, "account.codex").tap()
        XCTAssertFalse(app.buttons["account.claude"].exists, "one account is nothing to choose from")
        button(app, "Work · me@work.example · Team").tap()
        XCTAssertTrue(button(app, "account.codex").label.contains("Work"))
        capture(app, "accounts")
    }
    func testDeviceMemoryWithoutComputer() {
        let app = open("--test-paired", "--test-signed-in")
        button(app, "flight.settings").tap()
        button(app, "settings.memory").tap()
        app.segmentedControls.firstMatch.buttons["This device"].tap()
        button(app, "memory.add").tap()
        let field = app.descendants(matching: .any)["memory.text"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("I prefer tea")
        button(app, "memory.save").tap()
        button(app, "I prefer tea")
        app.segmentedControls.firstMatch.buttons["Off"].tap()
        XCTAssertFalse(app.buttons["I prefer tea"].exists)
        app.segmentedControls.firstMatch.buttons["This device"].tap()
        button(app, "I prefer tea")
    }
    func testSharedMemoryReusesMacConnection() {
        let app = open("--test-paired", "--test-signed-in")
        button(app, "flight.settings").tap()
        button(app, "settings.memory").tap()
        visible(app, "In Kestrel Settings on your computer, turn on Shared memory. Then show a code, copy its link and paste it here.")
        capture(app, "memory-setup")
        app.navigationBars["Memory"].buttons.firstMatch.tap()
        button(app, "settings.brain").tap()
        button(app, "provider.mac").tap()
        let key = app.secureTextFields["provider.key"].firstMatch
        XCTAssertTrue(key.waitForExistence(timeout: 5))
        key.tap()
        key.typeText("test-key")
        button(app, "provider.save").tap()
        visible(app, "Saved.")
        app.navigationBars["Your computer"].buttons.firstMatch.tap()
        button(app, "ai.done").tap()
        button(app, "settings.memory").tap()
        button(app, "The owner's name is Jun.")
        capture(app, "memory-paired")
    }
    /// The planner is the only way to run the phone. The older two are not offered.
    func testChoosingYourAI() {
        let app = open("--test-paired", "--test-signed-in")
        button(app, "flight.settings").tap()
        button(app, "settings.brain").tap()
        button(app, "provider.mac")
        for id in ["ai.plan", "ai.skydive", "ai.mix"] { XCTAssertFalse(app.buttons[id].exists) }
        XCTAssertFalse(app.staticTexts["Skydive"].exists || app.staticTexts["Your own mix"].exists)
        capture(app, "ai")
        button(app, "ai.done").tap()
    }
    func testForegroundTouch() {
        let app = open("--test-paired","--test-unfinished")
        defer { app.terminate() }
        button(app,"flight.settings").tap()
        button(app,"flight.test")
        capture(app,"settings")
        button(app,"flight.test").tap()
        button(app,"Test one tap")
        capture(app,"tap")
        button(app,"Test one tap").tap()
        visible(app,"No verified tap","A positive transport response is not an actual tap")
        button(app,"Test one tap").tap()
        visible(app,"Testing")
        button(app,"Cancel").tap()
        visible(app,"Test stopped")
        button(app,"Test one tap").tap()
        visible(app,"Testing")
        app.images["Local touch target"].firstMatch.tap()
        visible(app,"Touch verified","Only the actual event can confirm")
        capture(app,"target")
        app.navigationBars["Test one tap"].buttons.firstMatch.tap()
        // Setup checked the controls by itself when the app opened.
        button(app,"flight.connect")
    }
    func testCheckCannotStartSharing() {
        let app = open("--test-paired","--test-signed-in")
        defer { app.terminate() }
        if app.buttons["flight.skip"].exists { button(app,"flight.skip").tap() }
        button(app,"flight.settings").tap()
        button(app,"flight.check").tap()
        visible(app,"Controls verified")
        button(app,"flight.start")
        XCTAssertFalse(app.buttons["flight.stop"].exists)
        XCTAssertFalse(app.staticTexts["Share your screen"].exists)
    }
    func testErrorRecoveryAndSharingCancel() {
        let app = open("--test-paired","--test-signed-in","--test-error")
        defer { app.terminate() }
        if app.buttons["flight.skip"].exists { button(app,"flight.skip").tap() }
        if app.buttons["flight.dismiss"].exists {button(app,"flight.dismiss").tap()}
        button(app,"flight.start")
        capture(app,"ready")
        button(app,"flight.start").tap()
        visible(app,"Share your screen")
        capture(app,"sharing")
        let settings = app.buttons["flight.settings"].firstMatch
        XCTAssertTrue(!settings.exists || !settings.isHittable)
        button(app,"flight.stop").tap()
        button(app,"flight.start")
    }
}
