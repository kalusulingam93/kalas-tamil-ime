import SwiftUI
import UIKit
import os

/// A page to write on with a hardware keyboard. iPadOS never passes hardware
/// keys to a third-party keyboard, only to the app in front, so this is the one
/// place where the typewriter layout can work with one.
struct WritingView: View {
    @AppStorage("draft") private var text = ""
    @State private var tamil = true
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Picker("", selection: $tamil) {
                    Text("தமிழ்").tag(true)
                    Text("English").tag(false)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 260)
                Spacer()
                Button(copied ? "Copy ஆனது" : "எல்லாம் Copy") {
                    UIPasteboard.general.string = text
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copied = false }
                }
                .buttonStyle(.borderedProminent)
                .disabled(text.isEmpty)
                .accessibilityIdentifier("copy")
            }
            Text("வெளிப்புற கீபோர்டில் இங்கே அடித்து, copy செய்து மற்ற app-இல் paste செய்யவும். தமிழ்/English மாற Control + Space.")
                .font(.footnote).foregroundColor(.secondary)
            TypewriterTextEditor(text: $text, tamil: $tamil)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary))
        }
        .padding(16)
    }
}

private struct TypewriterTextEditor: UIViewRepresentable {
    @Binding var text: String
    @Binding var tamil: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> TypewriterTextView {
        let view = TypewriterTextView()
        view.delegate = context.coordinator
        view.text = text
        view.onToggle = { context.coordinator.parent.tamil.toggle() }
        return view
    }

    func updateUIView(_ view: TypewriterTextView, context: Context) {
        context.coordinator.parent = self
        view.tamil = tamil
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: TypewriterTextEditor
        init(_ parent: TypewriterTextEditor) { self.parent = parent }

        func textViewDidChange(_ textView: UITextView) {
            // Not while a syllable is open: only finished text is saved.
            if textView.markedTextRange == nil { parent.text = textView.text }
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            (textView as? TypewriterTextView)?.finish()
            parent.text = textView.text
        }
    }
}

/// Turns hardware keys into typewriter Tamil with the shared engine.
final class TypewriterTextView: UITextView {
    var onToggle: (() -> Void)?
    var tamil = true {
        didSet { if tamil != oldValue { finish() } }
    }

    private lazy var engine: Engine? = {
        guard let url = Bundle.main.url(forResource: "tamil-old-typewriter", withExtension: "json") else { return nil }
        do {
            return try Engine(layout: url)
        } catch {
            Logger(subsystem: "com.kalas.TamilTypewriter", category: "writing")
                .fault("Layout not loaded: \(String(describing: error), privacy: .public)")
            return nil
        }
    }()
    private var shown = ""

    init() {
        super.init(frame: .zero, textContainer: nil)
        font = .preferredFont(forTextStyle: .title2)
        adjustsFontForContentSizeCategory = true
        backgroundColor = .clear
        textContainerInset = UIEdgeInsets(top: 12, left: 8, bottom: 12, right: 8)
        autocorrectionType = .no
        autocapitalizationType = .none
        spellCheckingType = .no
        smartQuotesType = .no
        smartDashesType = .no
        smartInsertDeleteType = .no
        accessibilityIdentifier = "writing"
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    // MARK: Hardware keys

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var rest = Set<UIPress>()
        for press in presses {
            #if DEBUG
            if let key = press.key { NSLog("kalaskey press %d", key.keyCode.rawValue) }
            #endif
            if let key = press.key, handle(key) { continue }
            rest.insert(press)
        }
        if !rest.isEmpty { super.pressesBegan(rest, with: event) }
    }

    /// Whether the key was used. Unused keys get their usual meaning.
    private func handle(_ key: UIKey) -> Bool {
        if key.keyCode == .keyboardSpacebar, key.modifierFlags.contains(.control) {
            finish()
            onToggle?()
            return true
        }
        guard tamil, let engine, !Self.modifiers.contains(key.keyCode) else { return false }
        // Touching the text ends the composition without telling us.
        if !shown.isEmpty && markedTextRange == nil { forget() }
        guard key.modifierFlags.isDisjoint(with: [.command, .control, .alternate]) else {
            finish()
            return false
        }
        if key.keyCode == .keyboardDeleteOrBackspace {
            let output = engine.backspace()
            if output.consumed { apply(output) }
            return output.consumed
        }
        // By position, so the iPad's hardware keyboard setting does not matter.
        guard let character = character(for: key, engine: engine), let scalar = Unicode.Scalar(character) else {
            finish()
            return false
        }
        if !engine.isComposing { engine.setContext(context) }
        var output = engine.process(character)
        if !output.consumed { output.commit.append(Character(scalar)) }
        apply(output)
        return true
    }

    private func character(for key: UIKey, engine: Engine) -> UInt32? {
        if key.keyCode == .keyboardSpacebar { return 0x20 }
        if key.keyCode == .keyboardReturnOrEnter { return 0x0A }
        guard let scan = Self.scanCodes[key.keyCode.rawValue] else { return nil }
        let character = engine.physicalCharacter(scan: scan, shift: key.modifierFlags.contains(.shift),
                                                 capsLock: key.modifierFlags.contains(.alphaShift))
        return character == 0 ? nil : character
    }

    /// USB key codes to the set-1 scan codes used by the layout file.
    private static let scanCodes: [Int: UInt32] = {
        let letters: [UInt32] = [30, 48, 46, 32, 18, 33, 34, 35, 23, 36, 37, 38, 50, 49, 24, 25, 16, 19, 31, 20, 22, 47, 17, 45, 21, 44]
        let digits: [UInt32] = [2, 3, 4, 5, 6, 7, 8, 9, 10, 11]
        // - = [ ] \ (non-US #) ; ' ` , . /
        let symbols: [UInt32] = [12, 13, 26, 27, 43, 43, 39, 40, 41, 51, 52, 53]
        var codes: [Int: UInt32] = [:]
        for (first, list) in [(0x04, letters), (0x1E, digits), (0x2D, symbols)] {
            for (i, scan) in list.enumerated() { codes[first + i] = scan }
        }
        return codes
    }()

    private static let modifiers: Set<UIKeyboardHIDUsage> = [
        .keyboardLeftShift, .keyboardRightShift, .keyboardLeftControl, .keyboardRightControl, .keyboardLeftAlt,
        .keyboardRightAlt, .keyboardLeftGUI, .keyboardRightGUI, .keyboardCapsLock,
    ]

    /// Backspace that did not arrive as a key press.
    override func deleteBackward() {
        #if DEBUG
        NSLog("kalaskey deleteBackward")
        #endif
        if !shown.isEmpty, markedTextRange != nil, let engine {
            let output = engine.backspace()
            if output.consumed {
                apply(output)
                return
            }
        }
        super.deleteBackward()
    }

    // MARK: Text

    private var context: Engine.Context {
        let location = selectedRange.location
        guard location != NSNotFound, location > 0, location <= textStorage.length else { return .start }
        return .character((textStorage.string as NSString).character(at: location - 1))
    }

    func finish() {
        if markedTextRange != nil, let engine, engine.isComposing { apply(engine.flush()) }
        forget()
    }

    private func forget() {
        engine?.reset()
        shown = ""
    }

    private func apply(_ output: Engine.Output) {
        if !output.commit.isEmpty { insertText(output.commit) }
        if !output.preedit.isEmpty {
            setMarkedText(output.preedit, selectedRange: NSRange(location: output.preedit.utf16.count, length: 0))
        } else if output.commit.isEmpty && !shown.isEmpty {
            setMarkedText("", selectedRange: NSRange(location: 0, length: 0))
            unmarkText()
        }
        shown = output.preedit
        delegate?.textViewDidChange?(self)
    }
}
