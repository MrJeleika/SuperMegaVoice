import CoreGraphics

struct Hotkey: Codable, Equatable {
    static let modifierMask = CGEventFlags([.maskCommand, .maskAlternate, .maskControl, .maskShift]).rawValue
    static let `default` = Hotkey(keyCode: 50, modifiers: CGEventFlags.maskAlternate.rawValue, key: "`")

    var keyCode: Int64
    var modifiers: UInt64
    var key: String

    var label: String {
        let flags = CGEventFlags(rawValue: modifiers)
        let symbols: [(CGEventFlags, String)] = [
            (.maskControl, "⌃"), (.maskAlternate, "⌥"), (.maskShift, "⇧"), (.maskCommand, "⌘"),
        ]
        return symbols.filter { flags.contains($0.0) }.map(\.1).joined() + key
    }

    static func keyName(keyCode: UInt16, characters: String?) -> String {
        let named: [UInt16: String] = [
            36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "⎋", 123: "←", 124: "→", 125: "↓", 126: "↑",
        ]
        if let name = named[keyCode] { return name }
        guard let scalar = characters?.unicodeScalars.first, scalar.value > 0x20 else { return "Key \(keyCode)" }
        // AppKit reports function keys as private-use scalars starting at NSF1FunctionKey.
        if (0xF704...0xF726).contains(scalar.value) { return "F\(scalar.value - 0xF703)" }
        return (0xF700...0xF8FF).contains(scalar.value) ? "Key \(keyCode)" : String(scalar).uppercased()
    }
}
