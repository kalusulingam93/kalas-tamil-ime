import Cocoa
import InputMethodKit
import os

/// One instance per text input session. The class name is the
/// InputMethodServerControllerClass in Info.plist.
@objc(KalasInputController)
final class KalasInputController: IMKInputController {
    private static let log = Logger(subsystem: "com.kalas.inputmethod.TamilTypewriter", category: "input")
    private static let deleteKey: UInt16 = 51
    private static let anywhere = NSRange(location: NSNotFound, length: NSNotFound)

    /// Nil if the layout could not be loaded; keys then pass through unchanged.
    private lazy var engine: Engine? = {
        guard let url = Bundle.main.url(forResource: "tamil-old-typewriter", withExtension: "json") else {
            Self.log.fault("Layout file is missing from the bundle")
            return nil
        }
        do {
            return try Engine(layout: url)
        } catch {
            Self.log.fault("Layout not loaded: \(String(describing: error), privacy: .public)")
            return nil
        }
    }()

    /// Composing text currently shown in the application.
    private var shown = ""

    // MARK: Session

    override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        engine?.reset()
        shown = ""
        // Key positions must mean US QWERTY whatever Latin layout the user has.
        (sender as? IMKTextInput)?.overrideKeyboard(withKeyboardNamed: "com.apple.keylayout.US")
    }

    override func deactivateServer(_ sender: Any!) {
        finish(sender)
        super.deactivateServer(sender)
    }

    /// Called by the system on a click elsewhere, an input source switch and so on.
    override func commitComposition(_ sender: Any!) {
        finish(sender)
    }

    // MARK: Keys

    override func recognizedEvents(_ sender: Any!) -> Int {
        Int(NSEvent.EventTypeMask.keyDown.rawValue)
    }

    // The system can pass nil here (the emoji picker does), so nothing is force-unwrapped.
    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let engine, let event, event.type == .keyDown,
              let client = textInput(sender) else { return false }

        // .numericPad covers the numeric pad and the arrow keys.
        guard event.modifierFlags.isDisjoint(with: [.command, .control, .option, .numericPad]) else {
            finish(client)
            return false
        }

        if event.keyCode == Self.deleteKey {
            let output = engine.backspace()
            if output.consumed { apply(output, to: client) }
            return output.consumed
        }

        guard let scalar = event.characters?.unicodeScalars.first, event.characters?.unicodeScalars.count == 1 else {
            finish(client)
            return false
        }
        if !engine.isComposing { engine.setContext(context(of: client)) }
        let output = engine.process(scalar.value)
        apply(output, to: client)
        return output.consumed
    }

    // MARK: Application text

    private func textInput(_ sender: Any?) -> IMKTextInput? {
        if let input = sender as? IMKTextInput { return input }
        return client()
    }

    private func finish(_ sender: Any!) {
        guard let engine else { return }
        if engine.isComposing, let client = textInput(sender) {
            apply(engine.flush(), to: client)
        }
        engine.reset()
    }

    private func apply(_ output: Engine.Output, to client: IMKTextInput) {
        // insertText replaces the marked text.
        if !output.commit.isEmpty {
            client.insertText(output.commit, replacementRange: Self.anywhere)
        }
        if !output.preedit.isEmpty || (output.commit.isEmpty && !shown.isEmpty) {
            // Plain underline only. No font is set, here or anywhere else.
            let marked = NSAttributedString(string: output.preedit, attributes: [
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .markedClauseSegment: 0,
            ])
            let end = NSRange(location: output.preedit.utf16.count, length: 0)
            client.setMarkedText(marked, selectionRange: end, replacementRange: Self.anywhere)
        }
        shown = output.preedit
    }

    private func context(of client: IMKTextInput) -> Engine.Context {
        let selection = client.selectedRange()
        guard selection.location != NSNotFound else { return .unknown }
        if selection.location == 0 { return .start }
        let before = NSRange(location: selection.location - 1, length: 1)
        guard let unit = client.attributedSubstring(from: before)?.string.utf16.last else { return .unknown }
        return .character(unit)
    }
}
