import AppKit
import QuickTypeCore
import SwiftUI

@MainActor
enum SnapshotTool {
    static func renderBar(to path: String) {
        let model = SuggestionBarModel()
        let a = Snippet(abbreviation: "pmail", value: "you@example.com")
        let b = Snippet(abbreviation: "pmailw", value: "you@work-company.com")
        let c = Snippet(abbreviation: "pmaddr", value: "221B Baker Street\nLondon NW1 6XE")
        model.suggestion = Suggestion(query: "pm", candidates: [a, b, c], selectedIndex: 0, committed: false)

        var images: [NSImage] = []
        for scheme in [ColorScheme.light, .dark] {
            let view = SuggestionBar(model: model)
                .padding(16)
                .background(scheme == .light ? Color(white: 0.93) : Color(white: 0.15))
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
}
