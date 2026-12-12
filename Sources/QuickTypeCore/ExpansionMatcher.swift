import Foundation

/// Tracks recently typed characters and decides when an abbreviation was just completed.
///
/// Pure logic (no AppKit / CoreGraphics), so it is fully unit-testable.
public struct ExpansionMatcher {
    /// Maximum characters remembered; anything older can't be part of an abbreviation.
    public private(set) var maxLength: Int
    public private(set) var buffer: String = ""

    private var snippets: [Snippet] = []

    public init(snippets: [Snippet] = []) {
        maxLength = 64
        update(snippets: snippets)
    }

    /// Replace the active snippet set. Longest abbreviations are checked first so that
    /// `pmailw` wins over `mailw` when both exist.
    public mutating func update(snippets newSnippets: [Snippet]) {
        snippets = newSnippets
            .filter { $0.enabled && $0.isValid }
            .sorted { $0.abbreviation.count > $1.abbreviation.count }
        maxLength = max(64, (snippets.first?.abbreviation.count ?? 0) + 1)
        trim()
    }

    /// Forget everything typed so far (cursor moved, focus changed, Return pressed, ...).
    public mutating func reset() { buffer = "" }

    /// The user pressed Delete.
    public mutating func backspace() {
        if !buffer.isEmpty { buffer.removeLast() }
    }

    /// Feed typed text. Returns the snippet to expand if an abbreviation was just completed.
    /// On a match the buffer is cleared, so the expansion itself never re-triggers.
    public mutating func type(_ text: String) -> Snippet? {
        guard !text.isEmpty else { return nil }
        buffer.append(text)
        trim()

        for snippet in snippets where buffer.hasSuffix(snippet.abbreviation) {
            // Only expand at a word boundary: "xpmail" must not trigger "pmail".
            let before = buffer.dropLast(snippet.abbreviation.count)
            if let prev = before.last, prev.isLetter || prev.isNumber {
                continue
            }
            buffer = ""
            return snippet
        }
        return nil
    }

    private mutating func trim() {
        if buffer.count > maxLength {
            buffer = String(buffer.suffix(maxLength))
        }
    }
}
