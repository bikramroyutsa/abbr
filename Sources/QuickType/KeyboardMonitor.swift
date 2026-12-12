import AppKit
import ApplicationServices
import OSLog
import QuickTypeCore

/// Diagnostics only: never logs typed characters or snippet contents.
let qtLog = Logger(subsystem: "local.quicktype.QuickType", category: "monitor")

/// Marker stamped on every event QuickType synthesizes, so the tap can ignore its own output.
let quickTypeEventMarker: Int64 = 0x5154_5950 // "QTYP"

/// Watches keystrokes system-wide via a CGEventTap, drives the suggestion bar and expands
/// the chosen snippet.
///
/// Needs Accessibility permission. Keystrokes are only kept in memory (a short rolling
/// buffer) and are never written to disk or sent anywhere. macOS does not deliver
/// keystrokes from password fields (Secure Input) to event taps.
final class KeyboardMonitor {
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var engine = SuggestionEngine()
    private let expander = Expander()
    private let panel = SuggestionPanel()
    private var retryTimer: Timer?
    private var lastShown: Suggestion?
    private var loggedUntrusted = false

    var isEnabled = true {
        didSet { resetState() }
    }

    /// Called when the monitor starts/stops being able to see keystrokes.
    var onStatusChange: ((Bool) -> Void)?
    private(set) var isRunning = false {
        didSet { if oldValue != isRunning { onStatusChange?(isRunning) } }
    }

    init() {
        // Switching apps moves the caret somewhere else entirely.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.resetState() }
    }

    func update(snippets: [Snippet]) {
        engine.update(snippets: snippets)
        refreshPanel()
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
        guard AXIsProcessTrusted() else {
            if !loggedUntrusted { qtLog.notice("Accessibility not granted yet; waiting"); loggedUntrusted = true }
            isRunning = false
            return false
        }

        let types: [CGEventType] = [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }

        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let monitor = Unmanaged<KeyboardMonitor>.fromOpaque(refcon).takeUnretainedValue()
            let swallow = monitor.handle(type: type, event: event)
            return swallow ? nil : Unmanaged.passUnretained(event)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap, // active tap: needs only Accessibility, and can swallow bar keys
            eventsOfInterest: mask,
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            qtLog.error("Accessibility granted but event tap creation failed")
            isRunning = false
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.runLoopSource = source
        isRunning = true
        qtLog.notice("Event tap installed; listening for abbreviations")
        return true
    }

    /// Returns true if the event should be swallowed (not delivered to the app).
    private func handle(type: CGEventType, event: CGEvent) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            qtLog.notice("Event tap was disabled by the system; re-enabling")
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            resetState()
            return false
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            resetState() // caret probably moved
            return false
        case .keyDown:
            break
        default:
            return false
        }

        if event.getIntegerValueField(.eventSourceUserData) == quickTypeEventMarker { return false }
        guard isEnabled, !expander.isBusy else { return false }

        // Don't suggest while QuickType's own editor is focused.
        if NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier {
            resetState()
            return false
        }

        let action = engine.handle(decode(event))
        refreshPanel()

        switch action {
        case .passThrough:
            return false
        case .consume:
            return true
        case let .expand(snippet, deleteCount, append):
            qtLog.notice("Expanding a snippet")
            DispatchQueue.main.async { [expander] in
                expander.expand(deleting: deleteCount, with: snippet.value + append)
            }
            return true
        }
    }

    private func decode(_ event: CGEvent) -> KeyInput {
        let flags = event.flags
        // Shortcuts (paste, undo, select all...) and modified arrows change text unpredictably.
        if flags.contains(.maskCommand) || flags.contains(.maskControl) { return .reset }

        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let plain = !flags.contains(.maskShift) && !flags.contains(.maskAlternate)
        switch keyCode {
        case 51: return .backspace
        case 123: return plain ? .left : .reset
        case 124: return plain ? .right : .reset
        case 125: return plain ? .down : .reset
        case 126: return plain ? .up : .reset
        case 53: return .escape
        case 48: return plain ? .tab : .reset
        case 36, 76: return plain ? .enter : .reset
        case 117, 115, 119, 116, 121: return .reset // fwd-delete, home, end, page up/down
        default: break
        }

        var length = 0
        var chars = [UniChar](repeating: 0, count: 8)
        event.keyboardGetUnicodeString(maxStringLength: chars.count, actualStringLength: &length, unicodeString: &chars)
        guard length > 0 else { return .reset } // dead key / modifier only
        let text = String(utf16CodeUnits: chars, count: length)
        if text.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) {
            return .reset
        }
        return .text(text)
    }

    private func resetState() {
        engine.reset()
        refreshPanel()
    }

    /// Update the bar on the next run-loop turn, so the tap callback returns quickly
    /// (the bar looks up the caret position via Accessibility, which can take a moment).
    private func refreshPanel() {
        let current = engine.suggestion
        guard current != lastShown else { return }
        lastShown = current
        DispatchQueue.main.async { [weak self] in
            guard let self, self.lastShown == current else { return }
            if let current {
                qtLog.debug("Bar shown: \(current.candidates.count) candidate(s)")
            }
            self.panel.show(current)
        }
    }
}
