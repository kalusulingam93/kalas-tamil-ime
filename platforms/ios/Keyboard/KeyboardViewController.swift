import UIKit
import os

/// The on-screen keyboard. iPadOS gives third-party keyboards no access to a
/// hardware keyboard, so everything here comes from touches.
final class KeyboardViewController: UIInputViewController, KeyboardViewDelegate {
    private var engine: Engine?
    private var keyboard: KeyboardView?
    private var height: NSLayoutConstraint?

    /// Composing text currently shown in the app, and the text before it.
    private var shown = ""
    private var contextAtStart = ""
    private var lastChange = Date.distantPast

    override func viewDidLoad() {
        super.viewDidLoad()
        guard let url = Bundle.main.url(forResource: "tamil-old-typewriter", withExtension: "json") else { return }
        do {
            engine = try Engine(layout: url)
        } catch {
            Logger(subsystem: "com.kalas.TamilTypewriter", category: "keyboard")
                .fault("Layout not loaded: \(String(describing: error), privacy: .public)")
        }
        let keyboard = KeyboardView(layout: url, legend: { [weak self] in self?.engine?.legend($0) })
        keyboard.delegate = self
        keyboard.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(keyboard)
        NSLayoutConstraint.activate([
            keyboard.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            keyboard.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keyboard.topAnchor.constraint(equalTo: view.topAnchor),
            keyboard.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        self.keyboard = keyboard
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        forget()
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        keyboard?.searching = [.search, .google, .yahoo].contains(textDocumentProxy.returnKeyType ?? .default)
    }

    override func viewWillDisappear(_ animated: Bool) {
        finish()
        super.viewWillDisappear(animated)
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        keyboard?.setGlobeVisible(needsInputModeSwitchKey)
        guard view.bounds.width > 0, let keyboard else { return }
        // The system sizes the keyboard for its own layout; ours may have another row.
        let wanted = keyboard.preferredHeight(forWidth: view.bounds.width)
        if let height {
            if height.constant != wanted { height.constant = wanted }
        } else {
            let constraint = view.heightAnchor.constraint(equalToConstant: wanted)
            constraint.priority = UILayoutPriority(999)
            constraint.isActive = true
            height = constraint
        }
    }

    // MARK: Keys

    func keyboard(_ keyboard: KeyboardView, didType character: Character) {
        guard let engine, let scalar = character.unicodeScalars.first else {
            textDocumentProxy.insertText(String(character))
            return
        }
        resynchronize()
        if !engine.isComposing {
            contextAtStart = before
            engine.setContext(context)
        }
        var output = engine.process(scalar.value)
        if !output.consumed { output.commit.append(character) }
        apply(output)
    }

    func keyboardDidBackspace(_ keyboard: KeyboardView) {
        resynchronize()
        if let output = engine?.backspace(), output.consumed {
            apply(output)
        } else {
            textDocumentProxy.deleteBackward()
        }
    }

    func keyboardDidPressReturn(_ keyboard: KeyboardView) {
        finish()
        textDocumentProxy.insertText("\n")
    }

    func keyboardDidDismiss(_ keyboard: KeyboardView) {
        finish()
        dismissKeyboard()
    }

    func keyboard(_ keyboard: KeyboardView, configureGlobe button: UIButton) {
        button.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
    }

    // MARK: App text

    private var before: String { textDocumentProxy.documentContextBeforeInput ?? "" }

    private var context: Engine.Context {
        if let unit = before.utf16.last { return .character(unit) }
        return textDocumentProxy.hasText ? .unknown : .start
    }

    /// The user may have tapped elsewhere, or the app may have cleared its
    /// field, while a syllable was open. Nothing tells the keyboard reliably,
    /// so look before each key. The open syllable was already kept by the app.
    private func resynchronize() {
        // Right after our own change the app's answer may still be the old one.
        guard !shown.isEmpty, Date().timeIntervalSince(lastChange) > 0.6 else { return }
        let now = before
        // Apps differ in whether they count marked text as text before the cursor.
        if !agrees(now, contextAtStart + shown) && !agrees(now, contextAtStart) { forget() }
    }

    /// Compares only the ends: apps cut the context at sentences and lines.
    private func agrees(_ now: String, _ expected: String) -> Bool {
        if now.isEmpty { return expected.isEmpty || textDocumentProxy.hasText }
        let (n, e) = (String(now.suffix(8)), String(expected.suffix(8)))
        return n.hasSuffix(e) || e.hasSuffix(n)
    }

    private func finish() {
        if let engine, engine.isComposing { apply(engine.flush()) }
        forget()
    }

    private func forget() {
        engine?.reset()
        shown = ""
    }

    private func apply(_ output: Engine.Output) {
        let proxy = textDocumentProxy
        if !output.commit.isEmpty {
            // Replaces the marked text in one step. Marking the final text and
            // then unmarking it loses letters: the app gets both calls late.
            proxy.insertText(output.commit)
            contextAtStart += output.commit
        }
        if !output.preedit.isEmpty {
            mark(output.preedit)
        } else if output.commit.isEmpty && !shown.isEmpty {
            mark("")
            proxy.unmarkText()
        }
        shown = output.preedit
        lastChange = Date()
    }

    private func mark(_ text: String) {
        textDocumentProxy.setMarkedText(text, selectedRange: NSRange(location: text.utf16.count, length: 0))
    }
}
