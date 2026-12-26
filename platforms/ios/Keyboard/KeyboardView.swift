import UIKit

protocol KeyboardViewDelegate: AnyObject {
    func keyboard(_ keyboard: KeyboardView, didType character: Character)
    func keyboardDidBackspace(_ keyboard: KeyboardView)
    func keyboardDidPressReturn(_ keyboard: KeyboardView)
    func keyboardDidDismiss(_ keyboard: KeyboardView)
    func keyboard(_ keyboard: KeyboardView, configureGlobe button: UIButton)
}

/// Draws the keys. Which key sits where comes from the layout file: the whole
/// typewriter on an iPad, the "touch" rows on narrow screens.
final class KeyboardView: UIView, UIInputViewAudioFeedback {
    weak var delegate: KeyboardViewDelegate?
    var enableInputClicksWhenVisible: Bool { true }

    private struct LayoutFile: Decodable {
        struct Row: Decodable { let plain, shift: String }
        struct Layer: Decodable { let plain, shift: [[String]] }
        struct Touch: Decodable { let main, symbols: Layer }
        let physicalRows: [Row]
        let touch: Touch
    }

    private enum Shift { case off, once, locked }

    /// What a key does with and without Shift: a character or a {token}.
    private struct Key { let plain, shift: String }

    private let file: LayoutFile?
    private let legend: (Character) -> String?
    private let stack = UIStackView()
    private var buttons: [(KeyButton, Key)] = []
    private var shift = Shift.off
    private var symbols = false
    private var wide: Bool?
    private var globeVisible = true
    private var repeatTimer: Timer?

    init(layout url: URL, legend: @escaping (Character) -> String?) {
        file = (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(LayoutFile.self, from: $0) }
        self.legend = legend
        super.init(frame: .zero)
        stack.axis = .vertical
        stack.distribution = .fillEqually
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: 4),
            stack.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -4),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
        ])
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private static func isWide(_ width: CGFloat) -> Bool { width >= 600 }

    func preferredHeight(forWidth width: CGFloat) -> CGFloat {
        guard Self.isWide(width) else { return 224 }
        return width > 1000 ? 400 : 350
    }

    func setGlobeVisible(_ visible: Bool) {
        guard visible != globeVisible else { return }
        globeVisible = visible
        wide = nil
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let nowWide = Self.isWide(bounds.width)
        if bounds.width > 0, wide != nowWide {
            wide = nowWide
            rebuild()
        }
    }

    // MARK: Rows

    private var rows: [[Key]] {
        guard let file else { return [[Key(plain: "{globe}", shift: "{globe}")]] }
        func same(_ token: String) -> Key { Key(plain: token, shift: token) }
        if wide == true {
            var rows = file.physicalRows.map { zip($0.plain, $0.shift).map { Key(plain: String($0), shift: String($1)) } }
            guard rows.count == 4 else { return [] }
            // The file is in scan code order. Put these two where a Mac keyboard has them.
            if let i = rows[2].firstIndex(where: { $0.plain == "`" }) { rows[0].insert(rows[2].remove(at: i), at: 0) }
            if let i = rows[3].firstIndex(where: { $0.plain == "\\" }) { rows[1].append(rows[3].remove(at: i)) }
            // With the widths in weight(_:), every row is 14.5 keys wide and each key
            // stands above its neighbours as on a real keyboard, for touch typists.
            rows[1].insert(same("{tab}"), at: 0)
            rows[2].insert(same("{lock}"), at: 0)
            rows[0].append(same("{backspace}"))
            rows[2].append(same("{enter}"))
            rows[3] = [same("{shift}")] + rows[3] + [same("{shift}")]
            rows.append([same("{globe}"), same("{space}"), same("{dismiss}")])
            return rows
        }
        let layer = symbols ? file.touch.symbols : file.touch.main
        return zip(layer.plain, layer.shift).map { zip($0, $1).map(Key.init) }
    }

    private func rebuild() {
        stopRepeating()
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        buttons = []
        for row in rows {
            let line = UIStackView()
            line.spacing = 6
            var first: (UIView, CGFloat)?
            for key in row where globeVisible || key.plain != "{globe}" {
                let button = makeButton(key)
                line.addArrangedSubview(button)
                let weight = weight(key.plain)
                if let (reference, base) = first {
                    // A key two units wide also covers the gap between them.
                    let ratio = weight / base
                    let gaps = line.spacing * ((weight - 1) - ratio * (base - 1))
                    button.widthAnchor.constraint(equalTo: reference.widthAnchor, multiplier: ratio, constant: gaps).isActive = true
                } else {
                    first = (button, weight)
                }
                buttons.append((button, key))
            }
            stack.addArrangedSubview(line)
        }
        refresh()
    }

    /// Key widths. The wide ones are those of a Mac keyboard.
    private func weight(_ token: String) -> CGFloat {
        if wide == true {
            switch token {
            case "{backspace}", "{tab}": return 1.5
            case "{lock}", "{enter}": return 1.75
            case "{shift}", "{globe}", "{dismiss}": return 2.25
            case "{space}": return 10
            default: return 1
            }
        }
        switch token {
        case "{space}": return 6
        case "{shift}", "{backspace}", "{enter}", "{symbols}", "{main}": return 1.5
        default: return 1
        }
    }

    private func makeButton(_ key: Key) -> KeyButton {
        let button = KeyButton(special: key.plain.count > 1 && key.plain != "{space}")
        // Letters react on touch down, so that fast typing with two hands keeps its order.
        switch key.plain {
        case "{globe}":
            delegate?.keyboard(self, configureGlobe: button)
        case "{backspace}":
            button.addAction(UIAction { [weak self] _ in self?.startRepeating() }, for: .touchDown)
            button.addAction(UIAction { [weak self] _ in self?.stopRepeating() },
                             for: [.touchUpInside, .touchUpOutside, .touchCancel])
        default:
            button.addAction(UIAction { [weak self] _ in self?.press(key) }, for: .touchDown)
        }
        button.accessibilityIdentifier = "key-\(key.plain)"
        return button
    }

    /// Updates the key caps in place; replacing keys would cancel other touches.
    private func refresh() {
        for (button, key) in buttons {
            switch key.plain {
            case "{shift}": button.show(symbol: shift == .off ? "shift" : shift == .locked && wide != true ? "capslock.fill" : "shift.fill", label: "Shift")
            case "{lock}": button.show(symbol: shift == .locked ? "capslock.fill" : "capslock", label: "Shift lock")
            case "{tab}": button.show(symbol: "arrow.right.to.line", label: "Tab")
            case "{backspace}": button.show(symbol: "delete.left", label: "Backspace")
            case "{enter}": button.show(symbol: "return", label: "Enter")
            case "{globe}": button.show(symbol: "globe", label: "Next keyboard")
            case "{dismiss}": button.show(symbol: "keyboard.chevron.compact.down", label: "Hide keyboard")
            case "{space}": button.show(text: "தமிழ்", corner: nil, label: "Space")
            case "{symbols}": button.show(text: "123", corner: nil, label: "Numbers and symbols")
            case "{main}": button.show(text: "அஆ", corner: nil, label: "Letters")
            default:
                let plain = caption(key.plain), shifted = caption(key.shift)
                let current = shift == .off ? plain : shifted
                let other = shift == .off ? shifted : plain
                button.show(text: current, corner: wide == true ? other : nil, label: current)
            }
        }
    }

    private func caption(_ token: String) -> String {
        guard let character = token.first else { return "" }
        return legend(character) ?? token
    }

    // MARK: Presses

    private func press(_ key: Key) {
        UIDevice.current.playInputClick()
        switch key.plain {
        case "{shift}":
            // Narrow screens have no lock key, so a second tap locks.
            shift = shift == .off ? .once : shift == .once && wide != true ? .locked : .off
            refresh()
        case "{lock}":
            shift = shift == .locked ? .off : .locked
            refresh()
        case "{tab}": delegate?.keyboard(self, didType: "\t")
        case "{symbols}", "{main}":
            symbols = key.plain == "{symbols}"
            shift = .off
            // Not from inside the button's own touch: it is about to be removed.
            DispatchQueue.main.async { self.rebuild() }
        case "{enter}": delegate?.keyboardDidPressReturn(self)
        case "{dismiss}": delegate?.keyboardDidDismiss(self)
        case "{space}": delegate?.keyboard(self, didType: " ")
        default:
            guard let character = (shift == .off ? key.plain : key.shift).first else { return }
            delegate?.keyboard(self, didType: character)
            if shift == .once {
                shift = .off
                refresh()
            }
        }
    }

    private func startRepeating() {
        stopRepeating()
        UIDevice.current.playInputClick()
        delegate?.keyboardDidBackspace(self)
        repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
            self?.repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
                guard let self else { return }
                self.delegate?.keyboardDidBackspace(self)
            }
        }
    }

    private func stopRepeating() {
        repeatTimer?.invalidate()
        repeatTimer = nil
    }
}

/// One key: the current letter large, the other one small in the corner.
final class KeyButton: UIButton {
    private let main = UILabel()
    private let corner = UILabel()
    private let picture = UIImageView()
    private let normal: UIColor

    init(special: Bool) {
        normal = special ? .systemGray3 : UIColor { $0.userInterfaceStyle == .dark ? .systemGray2 : .white }
        super.init(frame: .zero)
        backgroundColor = normal
        layer.cornerRadius = 7
        layer.shadowOpacity = 0.25
        layer.shadowRadius = 0
        layer.shadowOffset = CGSize(width: 0, height: 1)
        main.textAlignment = .center
        main.adjustsFontSizeToFitWidth = true
        main.minimumScaleFactor = 0.5
        corner.textColor = .secondaryLabel
        picture.tintColor = .label
        picture.contentMode = .center
        for view in [main, corner, picture] {
            view.isUserInteractionEnabled = false
            addSubview(view)
        }
        isAccessibilityElement = true
        accessibilityTraits = .keyboardKey
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func show(text: String, corner other: String?, label: String) {
        main.text = text
        corner.text = other
        picture.image = nil
        accessibilityLabel = label
        setNeedsLayout()
    }

    func show(symbol: String, label: String) {
        main.text = nil
        corner.text = nil
        picture.image = UIImage(systemName: symbol)
        accessibilityLabel = label
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let small = corner.text?.isEmpty ?? true
        main.font = .systemFont(ofSize: min(bounds.height * 0.42, 26))
        corner.font = .systemFont(ofSize: min(bounds.height * 0.26, 16))
        main.frame = small ? bounds.insetBy(dx: 2, dy: 2)
            : CGRect(x: 2, y: bounds.height * 0.3, width: bounds.width - 4, height: bounds.height * 0.68)
        corner.frame = CGRect(x: 6, y: 3, width: bounds.width - 10, height: bounds.height * 0.32)
        picture.frame = bounds
    }

    override var isHighlighted: Bool {
        didSet { backgroundColor = isHighlighted ? .systemGray4 : normal }
    }
}
