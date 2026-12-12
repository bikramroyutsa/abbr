import Foundation
import Testing
@testable import QuickTypeCore

@Suite struct SuggestionEngineTests {
    let pmail = Snippet(abbreviation: "pmail", value: "me@example.com")
    let pmailw = Snippet(abbreviation: "pmailw", value: "me@work.com")
    let sig = Snippet(abbreviation: ";sig", value: "Regards")

    @discardableResult
    private func type(_ e: inout SuggestionEngine, _ s: String) -> [EngineAction] {
        s.map { e.handle(.text(String($0))) }
    }

    @Test func showsCandidatesForPrefix() {
        var e = SuggestionEngine(snippets: [pmail, pmailw])
        type(&e, "p")
        #expect(e.suggestion == nil) // below minimum length
        type(&e, "m")
        #expect(e.suggestion?.query == "pm")
        #expect(e.suggestion?.candidates == [pmail, pmailw])
        #expect(e.suggestion?.committed == false)
    }

    @Test func typingNeverExpandsByItself() {
        var e = SuggestionEngine(snippets: [pmail])
        let actions = type(&e, "pmail")
        #expect(actions.allSatisfy { $0 == .passThrough })
        #expect(e.suggestion?.committed == true)
    }

    @Test func tabExpandsSelected() {
        var e = SuggestionEngine(snippets: [pmail, pmailw])
        type(&e, "pm")
        #expect(e.handle(.tab) == .expand(pmail, deleteCount: 2, append: ""))
        #expect(e.suggestion == nil)
    }

    @Test func arrowsSwitchAndWrap() {
        var e = SuggestionEngine(snippets: [pmail, pmailw])
        type(&e, "pm")
        #expect(e.handle(.right) == .consume)
        #expect(e.suggestion?.selected == pmailw)
        #expect(e.handle(.right) == .consume)
        #expect(e.suggestion?.selected == pmail)
        #expect(e.handle(.left) == .consume)
        #expect(e.suggestion?.selected == pmailw)
        #expect(e.handle(.tab) == .expand(pmailw, deleteCount: 2, append: ""))
    }

    @Test func upMovesBackUpThenKeepsTextFromTopRow() {
        var e = SuggestionEngine(snippets: [pmail, pmailw])
        type(&e, "pm")
        #expect(e.handle(.down) == .consume)
        #expect(e.suggestion?.selected == pmailw)
        #expect(e.handle(.up) == .consume)
        #expect(e.suggestion?.selected == pmail) // moved back up, bar still open
        #expect(e.handle(.up) == .consume)
        #expect(e.suggestion == nil)             // up from the top row keeps the text
        #expect(e.handle(.text(" ")) == .passThrough)
    }

    @Test func spaceExpandsExactMatchAndKeepsTheSpace() {
        var e = SuggestionEngine(snippets: [pmail, pmailw])
        type(&e, "pmail")
        #expect(e.handle(.text(" ")) == .expand(pmail, deleteCount: 5, append: " "))
    }

    @Test func spaceAfterPartialPrefixIsJustASpace() {
        var e = SuggestionEngine(snippets: [pmail])
        type(&e, "pm")
        #expect(e.handle(.text(" ")) == .passThrough)
        #expect(e.suggestion == nil)
    }

    @Test func enterExpandsOnlyWhenCommitted() {
        var e = SuggestionEngine(snippets: [pmail])
        type(&e, "pm")
        #expect(e.handle(.enter) == .passThrough)
        type(&e, "pmail")
        #expect(e.handle(.enter) == .expand(pmail, deleteCount: 5, append: ""))
    }

    @Test func upArrowKeepsLiteralTextForThisWord() {
        var e = SuggestionEngine(snippets: [pmail])
        type(&e, "pmail")
        #expect(e.handle(.up) == .consume)
        #expect(e.suggestion == nil)
        #expect(e.handle(.text(" ")) == .passThrough) // no expansion
        type(&e, "pmail")
        #expect(e.suggestion != nil) // next word suggests again
    }

    @Test func arrowsPassThroughWhenBarHidden() {
        var e = SuggestionEngine(snippets: [pmail])
        type(&e, "hello")
        #expect(e.handle(.up) == .passThrough)
        #expect(e.handle(.tab) == .passThrough)
    }

    @Test func onlyAtWordStart() {
        var e = SuggestionEngine(snippets: [pmail])
        type(&e, "xpmail")
        #expect(e.suggestion == nil)
        e.reset()
        type(&e, "(pmail")
        #expect(e.suggestion?.query == "pmail")
    }

    @Test func backspaceUpdatesSuggestion() {
        var e = SuggestionEngine(snippets: [pmail])
        type(&e, "pmx")
        #expect(e.suggestion == nil)
        _ = e.handle(.backspace)
        #expect(e.suggestion?.query == "pm")
    }

    @Test func symbolAbbreviationsShowFromFirstChar() {
        var e = SuggestionEngine(snippets: [sig])
        type(&e, "hi ;")
        #expect(e.suggestion?.candidates == [sig])
        type(&e, "sig")
        #expect(e.handle(.tab) == .expand(sig, deleteCount: 4, append: ""))
    }

    @Test func punctuationThatContinuesAnAbbreviationIsNotATrigger() {
        let dotted = Snippet(abbreviation: "e.g", value: "for example")
        let e1 = Snippet(abbreviation: "e", value: "x")
        var e = SuggestionEngine(snippets: [dotted, e1])
        e.minQueryLength = 1
        type(&e, "e")
        #expect(e.suggestion?.committed == true)
        #expect(e.handle(.text(".")) == .passThrough) // "e." still a prefix of "e.g"
        #expect(e.suggestion?.query == "e.")
    }

    @Test func disabledAndInvalidSnippetsIgnored() {
        let off = Snippet(abbreviation: "pmail", value: "x", enabled: false)
        let bad = Snippet(abbreviation: "p mail", value: "x")
        var e = SuggestionEngine(snippets: [off, bad])
        type(&e, "pmail")
        #expect(e.suggestion == nil)
    }

    @Test func resetHidesBar() {
        var e = SuggestionEngine(snippets: [pmail])
        type(&e, "pm")
        _ = e.handle(.reset)
        #expect(e.suggestion == nil)
        #expect(e.buffer.isEmpty)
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
