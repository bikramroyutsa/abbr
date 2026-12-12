import AppKit
import ApplicationServices
import QuickTypeCore

/// Marker stamped on every event QuickType synthesizes, so the tap can ignore its own output.
let quickTypeEventMarker: Int64 = 0x5154_5950 // "QTYP"

/// Watches keystrokes system-wide via a CGEventTap and expands abbreviations.
///
/// Needs Accessibility permission. Keystrokes are only kept in memory (a short rolling
/// buffer of at most ~64 characters) and are never written to disk or sent anywhere.
/// macOS does not deliver keystrokes from password fields (Secure Input) to event taps.
final class KeyboardMonitor {
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var matcher = ExpansionMatcher()
    private let expander = Expander()
    private var retryTimer: Timer?

    var isEnabled = true {
        didSet { matcher.reset() }
    }

    /// Called when the monitor starts/stops being able to see keystrokes.
    var onStatusChange: ((Bool) -> Void)?
    private(set) var isRunning = false {
        didSet { if oldValue != isRunning { onStatusChange?(isRunning) } }
    }

    func update(snippets: [Snippet]) {
        matcher.update(snippets: snippets)
    }

    /// Starts the tap, or keeps retrying every 2s until Accessibility permission is granted.
    func start() {
        if installTap() { return }
        retryTimer?.invalidate()
        retryTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            if self.installTap() { t.invalidate(); self.retryTimer = nil }
        }
    }

    private func installTap() -> Bool {
        guard tap == nil else { return true }
        guard AXIsProcessTrusted() else { isRunning = false; return false }

        let types: [CGEventType] = [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }

        let callback: CGEventTapCallBack = { _, type, event, refcon in
            if let refcon {
                let monitor = Unmanaged<KeyboardMonitor>.fromOpaque(refcon).takeUnretainedValue()
                monitor.handle(type: type, event: event)
            }
            return Unmanaged.passUnretained(event)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap, // active tap needs only Accessibility; events pass through unchanged
            eventsOfInterest: mask,
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            isRunning = false
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.runLoopSource = source
        isRunning = true
        return true
    }

    private func handle(type: CGEventType, event: CGEvent) {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            matcher.reset()
            return
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            matcher.reset() // caret probably moved
            return
        case .keyDown:
            break
        default:
            return
        }

        if event.getIntegerValueField(.eventSourceUserData) == quickTypeEventMarker { return }
        guard isEnabled, !expander.isBusy else { return }

        // Don't expand while QuickType's own editor is focused, otherwise typing an
        // abbreviation into the editor would expand it.
        if NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier {
            matcher.reset()
            return
        }

        let flags = event.flags
        if flags.contains(.maskCommand) || flags.contains(.maskControl) {
            matcher.reset() // shortcuts (paste, undo, select all...) change the text unpredictably
            return
        }

        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        switch keyCode {
        case 51: // Delete (backspace)
            matcher.backspace()
            return
        case 36, 76, 48, 53, 117, 115, 119, 116, 121, 123, 124, 125, 126:
            // Return, Enter, Tab, Esc, Fwd-Delete, Home, End, PgUp, PgDn, arrows
            matcher.reset()
            return
        default:
            break
        }

        var length = 0
        var chars = [UniChar](repeating: 0, count: 8)
        event.keyboardGetUnicodeString(maxStringLength: chars.count, actualStringLength: &length, unicodeString: &chars)
        guard length > 0 else { return } // dead key / modifier only
        let text = String(utf16CodeUnits: chars, count: length)
        if text.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) {
            matcher.reset()
            return
        }

        if let snippet = matcher.type(text) {
            // Let the triggering keystroke reach the app first, then replace it.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { [expander] in
                expander.expand(deleting: snippet.abbreviation.count, with: snippet.value)
            }
        }
    }
}
