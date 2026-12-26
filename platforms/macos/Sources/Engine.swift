import Foundation

/// Swift face of the shared Rust engine. Main thread only.
final class Engine {
    struct Output {
        var commit = ""
        var preedit = ""
        var consumed = false
    }

    enum LoadError: Error, CustomStringConvertible {
        case layout(String)
        var description: String {
            switch self { case .layout(let message): return message }
        }
    }

    enum Context {
        case unknown, start, character(UInt16)
    }

    private let handle: OpaquePointer

    init(layout url: URL) throws {
        let json = try Data(contentsOf: url)
        var message = [CChar](repeating: 0, count: 256)
        let created = json.withUnsafeBytes { bytes in
            kte_engine_new(bytes.bindMemory(to: UInt8.self).baseAddress, bytes.count, &message, message.count)
        }
        guard let created else { throw LoadError.layout(String(cString: message)) }
        handle = created
    }

    deinit { kte_engine_free(handle) }

    var isComposing: Bool { kte_is_composing(handle) != 0 }

    func process(_ character: UInt32) -> Output { run { kte_process(handle, character, $0) } }
    func backspace() -> Output { run { kte_backspace(handle, $0) } }
    func flush() -> Output { run { kte_flush(handle, $0) } }
    func reset() { kte_reset(handle) }

    /// Key cap text, or nil if the layout leaves the key alone.
    func legend(_ character: Character) -> String? {
        guard let scalar = character.unicodeScalars.first else { return nil }
        var buffer = [UInt16](repeating: 0, count: 16)
        let length = kte_legend(handle, scalar.value, &buffer, buffer.count)
        return length == 0 ? nil : String(decoding: buffer.prefix(length), as: UTF16.self)
    }

    /// US QWERTY character for a set-1 scan code, 0 if the layout does not map it.
    func physicalCharacter(scan: UInt32, shift: Bool, capsLock: Bool) -> UInt32 {
        kte_physical_char(handle, scan, shift ? 1 : 0, capsLock ? 1 : 0)
    }

    func setContext(_ context: Context) {
        switch context {
        case .unknown: kte_set_context(handle, -1)
        case .start: kte_set_context(handle, 0)
        case .character(let unit): kte_set_context(handle, Int32(unit))
        }
    }

    private func run(_ body: (UnsafeMutablePointer<KteOutput>) -> Void) -> Output {
        var raw = KteOutput()
        body(&raw)
        return Output(commit: Self.string(raw.commit, raw.commit_len),
                      preedit: Self.string(raw.preedit, raw.preedit_len),
                      consumed: raw.consumed != 0)
    }

    /// C arrays arrive as tuples.
    private static func string<T>(_ units: T, _ length: UInt32) -> String {
        withUnsafeBytes(of: units) { String(decoding: $0.bindMemory(to: UInt16.self).prefix(Int(length)), as: UTF16.self) }
    }
}
