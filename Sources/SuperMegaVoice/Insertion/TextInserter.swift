import AppKit
import Carbon.HIToolbox

enum TextInserter {
    enum InsertionError: LocalizedError {
        case eventCreationFailed, focusChanged, secureInput

        var errorDescription: String? {
            switch self {
            case .eventCreationFailed: "Could not type the text."
            case .focusChanged: "Focus changed, typing stopped."
            case .secureInput: "A password field is focused, typing stopped."
            }
        }
    }

    // Stamped on every event we post so HotkeyMonitor's tap passes our own typing through.
    static let eventTag: Int64 = 0x534D56

    // Splits on grapheme boundaries so a surrogate pair or emoji sequence never straddles two events.
    // A newline gets a chunk of its own because it is posted as a Return key press.
    nonisolated static func chunks(_ text: String) -> [String] {
        var chunks: [String] = []
        var current = ""
        for character in text {
            if !current.isEmpty, character == "\n" || current == "\n" || current.utf16.count + character.utf16.count > 20 {
                chunks.append(current)
                current = ""
            }
            current.append(character)
        }
        if !current.isEmpty { chunks.append(current) }
        return chunks
    }

    static func type(_ text: String, into app: pid_t?) async throws {
        for chunk in chunks(text) {
            // Checked before every chunk: focus can move while a long text is being typed.
            guard let app, NSWorkspace.shared.frontmostApplication?.processIdentifier == app else {
                throw InsertionError.focusChanged
            }
            guard !IsSecureEventInputEnabled() else { throw InsertionError.secureInput }
            // Electron apps and terminals ignore a newline sent as a unicode string, they want the Return key.
            let isReturn = chunk == "\n"
            let units = Array(chunk.utf16)
            for keyDown in [true, false] {
                guard let event = CGEvent(keyboardEventSource: nil, virtualKey: isReturn ? 36 : 0, keyDown: keyDown)
                else { throw InsertionError.eventCreationFailed }
                // Clears modifiers still held from the shortcut so they do not turn the text into key commands.
                event.flags = []
                event.setIntegerValueField(.eventSourceUserData, value: eventTag)
                if !isReturn { event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units) }
                event.post(tap: .cghidEventTap)
            }
            // Some apps drop or reorder synthetic events that arrive in one burst.
            try await Task.sleep(for: .milliseconds(2))
        }
    }
}
