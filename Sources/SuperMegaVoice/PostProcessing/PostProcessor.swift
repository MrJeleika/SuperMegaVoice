import Foundation

nonisolated struct Replacement: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var from = ""
    var to = ""
}

nonisolated struct PostProcessor {
    var removeFillers: Bool
    var replacements: [Replacement]

    // Replacements run last and untouched: they are the user's literal intent, tidy only cleans up after fillers.
    func process(_ text: String) -> String {
        // Only the user's replacements may add a line break, which is typed as Return: text from the model never does.
        var text = String(String.UnicodeScalarView(text.unicodeScalars.map {
            Self.invisible.contains($0.properties.generalCategory) ? " " : $0
        }))
        if removeFillers { text = Self.stripFillers(text) }
        text = Self.tidy(text)
        return replace(text)
    }

    // AppKit reads private-use U+F700–U+F8FF alone in a key event as arrow, delete and function keys.
    private static let invisible: Set<Unicode.GeneralCategory> = [
        .control, .format, .lineSeparator, .paragraphSeparator, .privateUse, .unassigned,
    ]

    // "мм"/"mm" after a number is millimetres, and a lone letter is a word, so neither counts as a filler.
    private static let filler =
        #"(?<![\p{L}\p{N}-])(?:э+(?:-э+)+м*|э{2,}м*|э+м+|м+(?:-м+)+|u+[hm]+|e+r+m+|h+m{2,}|(?<!\d\s)(?:м{2,}|m{2,}))(?![\p{L}\p{N}-])(?:,|…|\.{2,})*+"#

    private static func stripFillers(_ text: String) -> String {
        var text = text
        // A capitalised filler that opened a sentence hands its capital to the word after it.
        let opener = #"(?i)(?:^\s*|[.!?…]\s+)(?-i:(?=\p{Lu}))(?:"# + filler + #"\s*)+(?-i:\p{Ll})"#
        while let match = text.range(of: opener, options: .regularExpression) {
            let letter = text.index(before: match.upperBound)
            let capital = text[letter].uppercased()
            // A letter with no capital, or a match ending inside a grapheme, would match again forever.
            guard capital != String(text[letter]) else { break }
            text.replaceSubrange(letter...letter, with: capital)
        }
        return text.replacingOccurrences(of: "(?i)" + filler, with: "", options: .regularExpression)
            .replacingOccurrences(of: #",\s*(?=[.!?]|$)"#, with: "", options: .regularExpression)
    }

    private func replace(_ text: String) -> String {
        replacements.filter { !$0.from.isEmpty }.reduce(text) { text, rule in
            let pattern = #"(?i)(?<![\p{L}\p{N}])"# + NSRegularExpression.escapedPattern(for: rule.from) + #"(?![\p{L}\p{N}])"#
            return text.replacingOccurrences(
                of: pattern, with: NSRegularExpression.escapedTemplate(for: rule.to), options: .regularExpression)
        }
    }

    private static func tidy(_ text: String) -> String {
        text.replacingOccurrences(of: #"[ \t]+([,.!?;:…])"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"[ \t]{2,}"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }
}
