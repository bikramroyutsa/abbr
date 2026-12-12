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
        panel.hasShadow = false // the bar draws its own shadow; the cat shouldn't get one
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

    /// Bar below the caret if there's room, otherwise above it; clamped to the screen.
    /// The window also holds the cat above the bar and a shadow margin, so offset by those.
    private func origin(for size: NSSize, near caret: CGRect) -> NSPoint {
        let screen = NSScreen.screens.first { $0.frame.intersects(caret) }
            ?? NSScreen.main ?? NSScreen.screens[0]
        let visible = screen.visibleFrame
        let gap: CGFloat = 6
        let top = BarLayout.outer + BarLayout.headroom // window top -> bar top
        var x = caret.minX - 10 - BarLayout.outer
        var y = caret.minY - gap - (size.height - top)  // bar's top just under the caret line
        if y < visible.minY { y = caret.maxY + gap - BarLayout.outer }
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

/// Layout of the bar + cat. The cat sits behind the bar's top edge with its paws over the frame,
/// like the Proyash logo where it holds a tablet.
enum BarLayout {
    static let catHeight: CGFloat = 66
    /// How far the cat's (flat-cut) bottom tucks behind the bar's frame.
    static let tuck: CGFloat = 2.5 // must stay <= frameWidth so the frame hides the cut
    static let catTrailingInset: CGFloat = 26
    static let frameWidth: CGFloat = 4.5
    /// Transparent margin so the bar's shadow isn't clipped by the window.
    static let outer: CGFloat = 10
    /// Height above the bar's top edge used by the cat.
    static var headroom: CGFloat { catHeight - tuck }
    static var catWidth: CGFloat {
        guard let s = Mascot.peek?.size, s.height > 0 else { return 0 }
        return catHeight * s.width / s.height
    }
}

struct SuggestionBar: View {
    @ObservedObject var model: SuggestionBarModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if let s = model.suggestion {
            let theme = ProyashTheme.current(scheme)
            ZStack(alignment: .topTrailing) {
                // 1. The cat, behind the bar.
                mascot(Mascot.peek)

                // 2. The bar, styled like the logo's tablet.
                BarBody(suggestion: s, theme: theme)
                    .padding(.top, BarLayout.headroom)

                // 3. The paws, on top of the frame, so the cat is "holding" the bar.
                mascot(Mascot.paws)
            }
            .padding(BarLayout.outer)
            .fixedSize()
        }
    }

    @ViewBuilder private func mascot(_ image: NSImage?) -> some View {
        if let image {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: BarLayout.catWidth, height: BarLayout.catHeight)
                .padding(.trailing, BarLayout.catTrailingInset)
        }
    }
}

private struct BarBody: View {
    let suggestion: Suggestion
    let theme: ProyashTheme

    var body: some View {
        let s = suggestion
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "pawprint.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.paw)
                ForEach(Array(s.candidates.enumerated()), id: \.element.id) { i, snippet in
                    Chip(snippet: snippet, query: s.query, selected: i == s.selectedIndex, theme: theme)
                }
            }
            HStack(spacing: 10) {
                Hint(keys: "⇥", label: s.committed ? "expand · space" : "expand", theme: theme)
                if s.candidates.count > 1 { Hint(keys: "← →", label: "switch", theme: theme) }
                Hint(keys: "↑", label: "keep “\(s.query)”", theme: theme)
            }
            .padding(.leading, 18)
        }
        .padding(.leading, 11)
        .padding(.trailing, 22) // room for the tablet's camera dot
        .padding(.vertical, 9)
        // Wide enough that the cat always has bar to hold on to.
        .frame(minWidth: BarLayout.catWidth + BarLayout.catTrailingInset + 40, alignment: .leading)
        .background(shape.fill(theme.screen))
        .overlay(shape.strokeBorder(theme.frame, lineWidth: BarLayout.frameWidth))
        .overlay(alignment: .trailing) {
            Circle().fill(theme.cameraDot).frame(width: 6, height: 6).padding(.trailing, 9)
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.18), radius: 7, y: 3)
    }
}

private struct Chip: View {
    let snippet: Snippet
    let query: String
    let selected: Bool
    let theme: ProyashTheme

    private var preview: String {
        let flat = snippet.value.replacingOccurrences(of: "\n", with: " ⏎ ")
        return flat.count > 30 ? String(flat.prefix(29)) + "…" : flat
    }

    var body: some View {
        HStack(spacing: 5) {
            // Typed part dimmer, remaining part bold, like autocomplete.
            (Text(query).foregroundColor(selected ? .white.opacity(0.75) : theme.chipTyped)
             + Text(String(snippet.abbreviation.dropFirst(query.count))).bold())
                .font(.system(size: 12, design: .monospaced))
            Text(preview)
                .font(.system(size: 12))
                .foregroundColor(selected ? .white.opacity(0.92) : theme.chipText.opacity(0.7))
                .lineLimit(1)
        }
        .foregroundColor(selected ? .white : theme.chipText)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(
            Capsule().fill(selected
                ? AnyShapeStyle(LinearGradient(colors: [theme.selectedFrom, theme.selectedTo],
                                               startPoint: .leading, endPoint: .trailing))
                : AnyShapeStyle(theme.chip))
        )
    }
}

private struct Hint: View {
    let keys: String
    let label: String
    let theme: ProyashTheme

    var body: some View {
        HStack(spacing: 3) {
            Text(keys)
                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(RoundedRectangle(cornerRadius: 3).fill(theme.keycap))
            Text(label).font(.system(size: 10))
        }
        .foregroundStyle(theme.hint)
    }
}
