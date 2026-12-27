import XCTest

/// Turns the keyboard on in Settings and types on it in the simulator.
final class TypingUITests: XCTestCase {
    private let app = XCUIApplication()

    /// Keys on the full iPad keyboard, Shift side first.
    private let shifted: [Character: Character] = {
        let pairs = [("!@#$%^&*()_+", "1234567890-="), ("QWERTYUIOP{}", "qwertyuiop[]"), ("ASDFGHJKL:\"~", "asdfghjkl;'`"), ("|ZXCVBNM<>?", "\\zxcvbnm,./")]
        return Dictionary(uniqueKeysWithValues: pairs.flatMap { zip($0.0, $0.1).map { ($0, $1) } })
    }()

    override func setUp() {
        continueAfterFailure = false
        app.launch()
        let field = app.textViews["field"]
        XCTAssertTrue(field.waitForExistence(timeout: 30))
        if !Self.enabled {
            enableInSettings()
            Self.enabled = true
        }
        field.tap()
        // The keyboard used last comes up first; the globe key goes round.
        for _ in 0..<7 where !key("f").waitForExistence(timeout: 6) {
            // iPadOS explains the globe key once.
            let tip = app.buttons["Continue"]
            if tip.exists {
                tip.tap()
                continue
            }
            let globe = app.buttons.matching(NSPredicate(format: "label IN %@", ["Next keyboard", "Next Keyboard", "Emoji"])).firstMatch
            if globe.exists { globe.tap() }
        }
        if !key("f").exists {
            attach("no-keyboard")
            print(app.debugDescription)
            XCTFail("The keyboard did not appear")
        }
    }

    private static var enabled = false

    /// The way the app's own instructions say.
    private func enableInSettings() {
        app.buttons["settings"].tap()
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        let keyboards = settings.descendants(matching: .any).matching(NSPredicate(format: "label == 'Keyboards'")).firstMatch
        if !keyboards.waitForExistence(timeout: 15) {
            // Settings sometimes stops at the list of apps.
            settings.descendants(matching: .any).matching(NSPredicate(format: "label == 'Kalas_Tamil (OT)'")).firstMatch.tap()
        }
        if !keyboards.waitForExistence(timeout: 15) {
            attach("settings")
            print(settings.debugDescription)
            XCTFail("No Keyboards entry in the app's settings")
        }
        keyboards.tap()
        let toggle = settings.switches.firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        // Tapping the row's middle does nothing; the switch is at its end.
        if toggle.value as? String != "1" { toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap() }
        attach("enabled")
        // A running app may not notice the new keyboard.
        app.terminate()
        app.launch()
        XCTAssertTrue(app.textViews["field"].waitForExistence(timeout: 30))
    }

    private func key(_ name: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "key-\(name)").firstMatch
    }

    private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func type(_ keys: String) {
        for character in keys {
            switch character {
            case " ": key("{space}").tap()
            case "\u{8}": key("{backspace}").tap()
            case "\n": key("{enter}").tap()
            default:
                if let plain = shifted[character] {
                    key("{shift}").tap()
                    key(String(plain)).tap()
                } else {
                    key(String(character)).tap()
                }
            }
        }
    }

    private var text: String { app.textViews["field"].value as? String ?? "" }

    /// The columns of Apple's own iPad keyboard, with the numbers above.
    func testKeysStandAsOnApplesKeyboard() {
        func left(_ name: String) -> CGFloat { key(name).frame.minX }
        let unit = left("2") - left("1")
        XCTAssertEqual((left("q") - left("1")) / unit, 0, accuracy: 0.05)
        XCTAssertEqual((left("a") - left("q")) / unit, 0.4, accuracy: 0.05)
        XCTAssertEqual((left("z") - left("q")) / unit, 1, accuracy: 0.05)
        XCTAssertEqual((left("p") - left("q")) / unit, 9, accuracy: 0.05)
        for name in "`1234567890-=qwertyuiop[]\\asdfghjkl;'zxcvbnm,./" { XCTAssertTrue(key(String(name)).isHittable, "\(name)") }
        key("{shift}").tap()
        key("{shift}").tap()
        key("z").tap()
        key("x").tap()
        key("{shift}").tap()
        type("z ")
        XCTAssertEqual(text, "ஷஓண ")
        XCUIDevice.shared.orientation = .landscapeLeft
        Thread.sleep(forTimeInterval: 2)
        attach("landscape")
        type("[g")
        XCTAssertEqual(text, "ஷஓண பு")
        XCUIDevice.shared.orientation = .portrait
    }

    func testWords() {
        type("jpk;H ")
        attach("keyboard")
        XCTAssertEqual(text, "தமிழ் ")
        type("A500 n]h;ll;y ")
        XCTAssertEqual(text, "தமிழ் ₹500 ஹோட்டல் ")
    }

    /// A syllable left open must stay where it was typed.
    func testTappingElsewhereWhileComposing() throws {
        type("mfmf kf kf")
        let original = "அகஅக மக மக"
        XCTAssertEqual(text, original)
        Thread.sleep(forTimeInterval: 1)
        app.textViews["field"].coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 12, dy: 24)).tap()
        Thread.sleep(forTimeInterval: 1)
        type("c ")
        // iPadOS picks the nearest word boundary, so only the rest is certain.
        let changed = text
        attach("elsewhere")
        XCTAssertEqual(changed.replacingOccurrences(of: "உ ", with: ""), original)
        try XCTSkipIf(changed.hasSuffix("உ "), "the tap did not move the cursor")
    }

    /// Hardware keys reach only the app itself, so this uses the writing page.
    /// Runs last: afterwards the simulator no longer offers the keys on screen.
    func testWritingPageWithHardwareKeyboard() {
        app.terminate()
        app.launch()
        app.buttons["எழுத"].firstMatch.tap()
        let page = app.textViews["writing"]
        XCTAssertTrue(page.waitForExistence(timeout: 10))
        page.tap()

        func press(_ keys: String) {
            for character in keys {
                if character == "\u{8}" { pressUSBKey(0x2A) }
                else if let plain = shifted[character] { app.typeKey(String(plain), modifierFlags: .shift) }
                else { app.typeKey(String(character), modifierFlags: []) }
            }
        }
        press("jpk;H A500 [g;jjf;k ")
        XCTAssertEqual(page.value as? String, "தமிழ் ₹500 புத்தகம் ")
        XCTAssertTrue(app.buttons["copy"].isEnabled)
        press("m ")
        app.typeKey(" ", modifierFlags: .control)
        press("ab")
        XCTAssertEqual(page.value as? String, "தமிழ் ₹500 புத்தகம் அ ab")
        app.typeKey(" ", modifierFlags: .control)
        press("\u{8}\u{8} bfh\u{8}\u{8}\u{8}c")
        attach("writing")
        press(" ")
        XCTAssertEqual(page.value as? String, "தமிழ் ₹500 புத்தகம் அ  உ ")
        // The page keeps its text.
        app.terminate()
        app.launch()
        app.buttons["எழுத"].firstMatch.tap()
        XCTAssertTrue(page.waitForExistence(timeout: 10))
        XCTAssertEqual(page.value as? String, "தமிழ் ₹500 புத்தகம் அ  உ ")
    }

    /// XCTest's typeKey cannot send Backspace, so this sends the USB key code itself.
    private func pressUSBKey(_ usage: UInt64) {
        typealias Make = @convention(c) (AnyClass, Selector, UInt64, UInt64, Double) -> NSObject?
        typealias Perform = @convention(c) (NSObject, Selector, NSObject, UnsafeMutablePointer<NSError?>?) -> Bool
        let make = NSSelectorFromString("deviceEventWithPage:usage:duration:")
        let perform = NSSelectorFromString("performDeviceEvent:error:")
        guard let type = NSClassFromString("XCDeviceEvent"), let maker = class_getClassMethod(type, make),
              let performer = class_getInstanceMethod(XCUIDevice.self, perform),
              let event = unsafeBitCast(method_getImplementation(maker), to: Make.self)(type, make, 7, usage, 0.05)
        else { return XCTFail("this Xcode cannot send USB key codes") }
        XCTAssertTrue(unsafeBitCast(method_getImplementation(performer), to: Perform.self)(XCUIDevice.shared, perform, event, nil))
    }

    func testBackspaceAndReturn() {
        type("f;\u{8}f")
        XCTAssertEqual(text, "கக")
        type("bfh\u{8}\u{8}\u{8}m\n[g")
        XCTAssertEqual(text, "ககஅ\nபு")
        type("\u{8}\u{8}")
        XCTAssertEqual(text, "ககஅ")
    }
}
