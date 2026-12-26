import XCTest

/// Types on the real keyboard in the simulator. The keyboard has to be enabled
/// first; see scripts/test-simulator.sh.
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
        field.tap()
        if !key("f").waitForExistence(timeout: 15) {
            attach("no-keyboard")
            print(app.debugDescription)
            XCTFail("The keyboard did not appear")
        }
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

    func testWords() {
        type("jpk;H ")
        attach("keyboard")
        XCTAssertEqual(text, "தமிழ் ")
        type("A500 n]h;ll;y ")
        XCTAssertEqual(text, "தமிழ் ₹500 ஹோட்டல் ")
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
