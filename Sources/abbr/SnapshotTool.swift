import AppKit
import abbrCore
import SwiftUI

@MainActor
enum SnapshotTool {
    static func renderBar(to path: String) {
        let a = Snippet(abbreviation: "pmail", value: "you@example.com")
        let b = Snippet(abbreviation: "pmailw", value: "you@work-company.com")
        let c = Snippet(abbreviation: "pmaddr", value: "221B Baker Street\nLondon NW1 6XE")
        let full = Suggestion(query: "pm", candidates: [a, b, c], selectedIndex: 0, committed: false)
        let single = Suggestion(query: "pmail", candidates: [a], selectedIndex: 0, committed: true)
        let picked = Suggestion(query: "pm", candidates: [a, b, c], selectedIndex: 1, committed: true)

        var images: [NSImage] = []
        for (scheme, suggestion) in [(ColorScheme.light, full), (.dark, picked), (.light, single)] {
            let m = SuggestionBarModel()
            m.suggestion = suggestion
            let view = SuggestionBar(model: m)
                .padding(16)
                .background(scheme == .light ? Color(white: 0.96) : Color(white: 0.12))
                .environment(\.colorScheme, scheme)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            if let img = renderer.nsImage { images.append(img) }
        }
        guard !images.isEmpty else { return }
        let w = images.map(\.size.width).max()!
        let h = images.map(\.size.height).reduce(0, +)
        let out = NSImage(size: NSSize(width: w, height: h))
        out.lockFocus()
        var y = h
        for img in images { y -= img.size.height; img.draw(at: NSPoint(x: 0, y: y), from: .zero, operation: .copy, fraction: 1) }
        out.unlockFocus()
        if let tiff = out.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: path))
        }
    }

    static func renderEditor(to path: String) {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("abbr-snapshot-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let model = SnippetsModel(store: SnippetStore(fileURL: tmp))
        model.snippets = [
            Snippet(abbreviation: "pmail", value: "alex@example.com"),
            Snippet(abbreviation: "pmailw", value: "alex@acme-corp.example"),
            Snippet(abbreviation: "addr", value: "221B Baker Street\nLondon NW1 6XE"),
            Snippet(abbreviation: ";sig", value: "Best regards,\nAlex Rivera"),
            Snippet(abbreviation: "ty", value: "Thanks so much—appreciate it!")
        ]
        let state = EditorState()
        state.selection = model.snippets.first?.id

        let view = EditorView(model: model, state: state)
            .frame(width: 720, height: 420)
        let host = NSHostingController(rootView: view)
        let window = NSWindow(contentViewController: host)
        window.setContentSize(NSSize(width: 720, height: 420))
        window.appearance = NSAppearance(named: .aqua)
        window.layoutIfNeeded()
        host.view.layoutSubtreeIfNeeded()

        let bounds = host.view.bounds
        guard let rep = host.view.bitmapImageRepForCachingDisplay(in: bounds) else { return }
        host.view.cacheDisplay(in: bounds, to: rep)
        if let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: path))
        }
    }
}
