import AppKit
import ApplicationServices
import QuickTypeCore
import SwiftUI

/// Observable wrapper so SwiftUI can redraw the bar.
final class SuggestionBarModel: ObservableObject {
    @Published var suggestion: Suggestion?
}

/// A small floating, non-activating bar shown next to the text cursor.
/// It never takes focus, so the app you're typing in keeps receiving keystrokes.
final class SuggestionPanel {
    private let model = SuggestionBarModel()
    private let panel: NSPanel
    private let hosting: NSHostingView<SuggestionBar>
    /// Where the bar was anchored for the current word, so it doesn't jump around per keystroke.
    private var anchor: CGRect?
    private var anchoredQueryStart: String?

    init() {
        hosting = NSHostingView(rootView: SuggestionBar(model: model))
        panel = NSPanel(contentRect: .zero,
                        styleMask: [.nonactivatingPanel, .borderless],
                        backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.contentView = hosting
    }

    func show(_ suggestion: Suggestion?) {
        guard let suggestion else { hide(); return }

        // Re-anchor when a new word starts; otherwise keep the bar where it is.
        let wordKey = String(suggestion.query.prefix(1))
        if !panel.isVisible || anchor == nil || anchoredQueryStart != wordKey {
            anchor = CaretLocator.caretRect() ?? CaretLocator.mouseRect()
            anchoredQueryStart = wordKey
        }

        model.suggestion = suggestion
        hosting.layoutSubtreeIfNeeded()
        let size = hosting.fittingSize
        panel.setContentSize(size)
        panel.setFrameOrigin(origin(for: size, near: anchor!))
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    func hide() {
        anchor = nil
        anchoredQueryStart = nil
        if panel.isVisible { panel.orderOut(nil) }
        model.suggestion = nil
    }

    /// Below the caret if there's room, otherwise above it; clamped to the screen.
    private func origin(for size: NSSize, near caret: CGRect) -> NSPoint {
        let screen = NSScreen.screens.first { $0.frame.intersects(caret) }
            ?? NSScreen.main ?? NSScreen.screens[0]
        let visible = screen.visibleFrame
        let gap: CGFloat = 6
        var x = caret.minX - 10
        var y = caret.minY - gap - size.height
        if y < visible.minY { y = caret.maxY + gap }
        x = min(max(x, visible.minX + 4), visible.maxX - size.width - 4)
        y = min(max(y, visible.minY + 4), visible.maxY - size.height - 4)
        return NSPoint(x: x, y: y)
    }
}

/// Finds the text cursor on screen via the Accessibility API (Cocoa coordinates).
enum CaretLocator {
    static func caretRect() -> CGRect? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.15)
        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success,
              let focusedRef, CFGetTypeID(focusedRef) == AXUIElementGetTypeID() else { return nil }
        let element = focusedRef as! AXUIElement

        var rangeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &rangeRef) == .success,
              let rangeRef, CFGetTypeID(rangeRef) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        AXValueGetValue(rangeRef as! AXValue, .cfRange, &range)

        // Many apps return an empty rect for a zero-length caret, so measure the previous
        // character instead and use its right edge.
        var useTrailingEdge = false
        if range.length == 0 && range.location > 0 {
            range = CFRange(location: range.location - 1, length: 1)
            useTrailingEdge = true
        }
        guard let rangeValue = AXValueCreate(.cfRange, &range) else { return nil }

        var boundsRef: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(
                element, kAXBoundsForRangeParameterizedAttribute as CFString, rangeValue, &boundsRef) == .success,
              let boundsRef, CFGetTypeID(boundsRef) == AXValueGetTypeID() else { return nil }
        var rect = CGRect.zero
        AXValueGetValue(boundsRef as! AXValue, .cgRect, &rect)
        guard rect.height > 0, rect.origin != .zero || rect.width > 0 else { return nil }
        if useTrailingEdge { rect = CGRect(x: rect.maxX, y: rect.minY, width: 1, height: rect.height) }
        return flip(rect)
    }

    /// Fallback when an app doesn't expose its caret: anchor under the mouse pointer.
    static func mouseRect() -> CGRect {
        let p = NSEvent.mouseLocation
        return CGRect(x: p.x, y: p.y - 4, width: 1, height: 18)
    }

    /// AX uses top-left origin on the primary screen; Cocoa uses bottom-left.
    private static func flip(_ r: CGRect) -> CGRect {
        let primaryHeight = NSScreen.screens.first?.frame.maxY ?? 0
        return CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
    }
}

// MARK: - The bar itself

struct SuggestionBar: View {
    @ObservedObject var model: SuggestionBarModel

    var body: some View {
        if let s = model.suggestion {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.pink)
                    ForEach(Array(s.candidates.enumerated()), id: \.element.id) { i, snippet in
                        Chip(snippet: snippet, query: s.query, selected: i == s.selectedIndex)
                    }
                }
                HStack(spacing: 10) {
                    Hint(keys: "⇥", label: s.committed ? "expand · space" : "expand")
                    if s.candidates.count > 1 { Hint(keys: "← →", label: "switch") }
                    Hint(keys: "↑", label: "keep “\(s.query)”")
                }
                .padding(.leading, 18)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(.regularMaterial)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08))
            )
            .fixedSize()
        }
    }
}

private struct Chip: View {
    let snippet: Snippet
    let query: String
    let selected: Bool

    private var preview: String {
        let flat = snippet.value.replacingOccurrences(of: "\n", with: " ⏎ ")
        return flat.count > 30 ? String(flat.prefix(29)) + "…" : flat
    }

    var body: some View {
        HStack(spacing: 5) {
            // Typed part dimmer, remaining part bold, like autocomplete.
            (Text(query).foregroundColor(selected ? .white.opacity(0.75) : .secondary)
             + Text(String(snippet.abbreviation.dropFirst(query.count))).bold())
                .font(.system(size: 12, design: .monospaced))
            Text(preview)
                .font(.system(size: 12))
                .foregroundColor(selected ? .white.opacity(0.9) : .secondary)
                .lineLimit(1)
        }
        .foregroundColor(selected ? .white : .primary)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(
            Capsule().fill(selected
                ? AnyShapeStyle(LinearGradient(colors: [.pink, .purple], startPoint: .leading, endPoint: .trailing))
                : AnyShapeStyle(Color.primary.opacity(0.06)))
        )
    }
}

private struct Hint: View {
    let keys: String
    let label: String

    var body: some View {
        HStack(spacing: 3) {
            Text(keys)
                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(RoundedRectangle(cornerRadius: 3).fill(Color.primary.opacity(0.1)))
            Text(label).font(.system(size: 10))
        }
        .foregroundStyle(.secondary)
    }
}
