import Foundation
import Testing
@testable import QuickTypeCore

@Suite struct ExpansionMatcherTests {
    let mail = Snippet(abbreviation: "pmail", value: "me@example.com")

    private func typeEach(_ m: inout ExpansionMatcher, _ s: String) -> Snippet? {
        var hit: Snippet?
        for ch in s { if let r = m.type(String(ch)) { hit = r } }
        return hit
    }

    @Test func expandsWhenAbbreviationTyped() {
        var m = ExpansionMatcher(snippets: [mail])
        #expect(typeEach(&m, "pmail") == mail)
        #expect(m.buffer.isEmpty)
    }

    @Test func expandsAfterSpaceOrPunctuation() {
        var m = ExpansionMatcher(snippets: [mail])
        #expect(typeEach(&m, "email: pmail") == mail)
        var m2 = ExpansionMatcher(snippets: [mail])
        #expect(typeEach(&m2, "(pmail") == mail)
    }

    @Test func doesNotExpandInsideWord() {
        var m = ExpansionMatcher(snippets: [mail])
        #expect(typeEach(&m, "xpmail") == nil)
    }

    @Test func backspaceCorrectsTypos() {
        var m = ExpansionMatcher(snippets: [mail])
        _ = typeEach(&m, "pmx")
        m.backspace()
        #expect(typeEach(&m, "ail") == mail)
    }

    @Test func resetClearsPartialInput() {
        var m = ExpansionMatcher(snippets: [mail])
        _ = typeEach(&m, "pma")
        m.reset()
        #expect(typeEach(&m, "il") == nil)
    }

    @Test func longestAbbreviationWins() {
        let short = Snippet(abbreviation: "addr", value: "short")
        let long = Snippet(abbreviation: "waddr", value: "long")
        // Boundary rule keeps "addr" from firing inside "waddr"; long one must match.
        var m = ExpansionMatcher(snippets: [short, long])
        #expect(typeEach(&m, "waddr") == long)
    }

    @Test func disabledAndInvalidSnippetsIgnored() {
        let off = Snippet(abbreviation: "pmail", value: "x", enabled: false)
        let bad = Snippet(abbreviation: "p mail", value: "x")
        var m = ExpansionMatcher(snippets: [off, bad])
        #expect(typeEach(&m, "pmail") == nil)
        #expect(typeEach(&m, " p mail") == nil)
    }

    @Test func symbolAbbreviations() {
        let s = Snippet(abbreviation: ";sig", value: "Regards")
        var m = ExpansionMatcher(snippets: [s])
        #expect(typeEach(&m, "hello ;sig") == s)
    }
}

@Suite struct SnippetStoreTests {
    @Test func roundTripsAndUsesPrivatePermissions() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = SnippetStore(fileURL: dir.appendingPathComponent("snippets.json"))

        #expect(try store.load().isEmpty)
        let items = [Snippet(abbreviation: "pmail", value: "me@example.com"),
                     Snippet(abbreviation: "addr", value: "Line 1\nLine 2")]
        try store.save(items)
        #expect(try store.load() == items)

        let attrs = try FileManager.default.attributesOfItem(atPath: store.fileURL.path)
        #expect((attrs[.posixPermissions] as? NSNumber)?.intValue == 0o600)
    }

    @Test func decodesHandWrittenJSONWithoutIds() throws {
        let json = #"[{"abbreviation":"pmail","value":"me@example.com"}]"#
        let s = try JSONDecoder().decode([Snippet].self, from: Data(json.utf8))
        #expect(s.first?.abbreviation == "pmail")
        #expect(s.first?.enabled == true)
    }
}
