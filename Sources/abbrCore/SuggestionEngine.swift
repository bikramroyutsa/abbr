import Foundation

/// What the suggestion bar is currently offering.
public struct Suggestion: Equatable {
    /// The typed text the candidates match (this is what gets deleted on expansion).
    public var query: String
    /// Matching snippets: exact match first, then shortest abbreviation, then A–Z.
    public var candidates: [Snippet]
    public var selectedIndex: Int
    /// True when Space/Return/punctuation should expand the selection: either the query
    /// exactly equals the selected abbreviation, or the user picked it with the arrows.
    public var committed: Bool

    public var selected: Snippet { candidates[selectedIndex] }

    public init(query: String, candidates: [Snippet], selectedIndex: Int = 0, committed: Bool = false) {
        self.query = query
        self.candidates = candidates
        self.selectedIndex = selectedIndex
        self.committed = committed
    }
}

/// Keys the engine cares about, already decoded from raw key events.
public enum KeyInput: Equatable {
    case text(String)
    case backspace
    case left, right, up, down
    case escape, tab, enter
    /// Anything that moves the caret or changes text unpredictably (click, ⌘-shortcut, Home...).
    case reset
}

public enum EngineAction: Equatable {
    /// Let the key reach the app.
    case passThrough
    /// Swallow the key (it was used to drive the suggestion bar).
    case consume
    /// Swallow the key, delete `deleteCount` characters and insert the snippet value + `append`.
    case expand(Snippet, deleteCount: Int, append: String)
}

/// Pure state machine behind the suggestion bar: no AppKit, fully unit-testable.
///
/// Keys while the bar is visible:
/// - ↓ / ↑       move down / up the (vertical) list; ← / → do the same
/// - Tab         expand the selected candidate
/// - Space, punctuation, Return   expand, but only when `committed` (exact match or picked)
/// - ↑ on the first row, or Esc   dismiss and keep what you typed (until the next word)
public struct SuggestionEngine {
    public var minQueryLength = 2
    public var maxCandidates = 6

    public private(set) var buffer = ""
    public private(set) var suggestion: Suggestion?

    private var snippets: [Snippet] = []
    private var suppressed = false
    private let maxBuffer = 128

    public init(snippets: [Snippet] = []) {
        update(snippets: snippets)
    }

    public mutating func update(snippets new: [Snippet]) {
        snippets = new.filter { $0.enabled && $0.isValid }
        recompute()
    }

    public mutating func handle(_ key: KeyInput) -> EngineAction {
        if let s = suggestion {
            switch key {
            case .left:
                select(s.selectedIndex - 1); return .consume
            case .right, .down:
                select(s.selectedIndex + 1); return .consume
            case .up where s.selectedIndex > 0:
                select(s.selectedIndex - 1); return .consume
            case .up, .escape: // ↑ from the top row "leaves" the list: keep the typed text
                suppressed = true
                suggestion = nil
                return .consume
            case .tab:
                return expand(s, append: "")
            case .enter:
                if s.committed { return expand(s, append: "") }
                reset()
                return .passThrough
            case .text(let t):
                if s.committed, t.count == 1, let ch = t.first, Self.endsWord(ch),
                   !s.candidates.contains(where: { $0.abbreviation.hasPrefix(s.query + t) }) {
                    return expand(s, append: t)
                }
            default:
                break
            }
        }

        switch key {
        case .text(let t):
            append(t)
        case .backspace:
            if !buffer.isEmpty { buffer.removeLast() }
            recompute()
        case .left, .right, .up, .down, .escape, .tab, .enter, .reset:
            reset()
        }
        return .passThrough
    }

    public mutating func reset() {
        buffer = ""
        suppressed = false
        suggestion = nil
    }

    // MARK: - Internals

    private static func endsWord(_ ch: Character) -> Bool {
        ch.isWhitespace || ch.isPunctuation || ch.isSymbol
    }

    private mutating func append(_ t: String) {
        buffer.append(t)
        if buffer.count > maxBuffer { buffer = String(buffer.suffix(maxBuffer)) }
        if t.contains(where: \.isWhitespace) { suppressed = false } // new word
        recompute()
    }

    private mutating func expand(_ s: Suggestion, append: String) -> EngineAction {
        let action = EngineAction.expand(s.selected, deleteCount: s.query.count, append: append)
        buffer = append
        suppressed = false
        suggestion = nil
        return action
    }

    private mutating func select(_ index: Int) {
        guard var s = suggestion, !s.candidates.isEmpty else { return }
        let n = s.candidates.count
        s.selectedIndex = ((index % n) + n) % n
        s.committed = true
        suggestion = s
    }

    private mutating func recompute() {
        guard !suppressed, let (query, candidates) = findQuery() else {
            suggestion = nil
            return
        }
        // Keep the user's pick if it still matches; otherwise start at the best match.
        var index = 0
        var picked = false
        if let old = suggestion, old.committed, old.query != query,
           let i = candidates.firstIndex(of: old.selected), candidates[i].abbreviation != query {
            index = i; picked = true
        }
        let exact = candidates[index].abbreviation == query
        suggestion = Suggestion(query: query, candidates: candidates, selectedIndex: index,
                                committed: exact || picked)
    }

    /// Finds the longest word-start suffix of the buffer that is a prefix of some abbreviation.
    private func findQuery() -> (String, [Snippet])? {
        let chars = Array(buffer)
        var runStart = chars.count
        while runStart > 0, !chars[runStart - 1].isWhitespace { runStart -= 1 }
        guard runStart < chars.count else { return nil }

        for start in runStart..<chars.count {
            // A query must begin at a word start: after whitespace, at the buffer start,
            // or right after a non-alphanumeric character. "xpm" never matches "pmail".
            if start > runStart {
                let prev = chars[start - 1]
                if prev.isLetter || prev.isNumber { continue }
            }
            let query = String(chars[start...])
            let first = chars[start]
            let minLen = (first.isLetter || first.isNumber) ? minQueryLength : 1
            guard query.count >= minLen else { continue }

            let matches = snippets.filter { $0.abbreviation.hasPrefix(query) }
            guard !matches.isEmpty else { continue }
            let sorted = matches.sorted {
                let e0 = $0.abbreviation == query, e1 = $1.abbreviation == query
                if e0 != e1 { return e0 }
                if $0.abbreviation.count != $1.abbreviation.count {
                    return $0.abbreviation.count < $1.abbreviation.count
                }
                return $0.abbreviation < $1.abbreviation
            }
            return (query, Array(sorted.prefix(maxCandidates)))
        }
        return nil
    }
}
