import AppKit
import ApplicationServices
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let model = SnippetsModel()
    private let monitor = KeyboardMonitor()
    private var statusItem: NSStatusItem!
    private var editorWindow: NSWindow?

    private let enabledKey = "expansionEnabled"
    private var enabled: Bool {
        get { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey); monitor.isEnabled = newValue; updateIcon() }
    }

    private static let showEditorNotification = Notification.Name("local.quicktype.showEditor")

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Only one copy may watch the keyboard. If another is already running (e.g. a second
        // copy of the app was opened), ask it to show its editor and quit this one.
        let myPID = ProcessInfo.processInfo.processIdentifier
        let bundleID = Bundle.main.bundleIdentifier ?? "local.quicktype.QuickType"
        if NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .contains(where: { $0.processIdentifier != myPID }) {
            DistributedNotificationCenter.default().postNotificationName(
                Self.showEditorNotification, object: nil, userInfo: nil, deliverImmediately: true)
            NSApp.terminate(nil)
            return
        }
        DistributedNotificationCenter.default().addObserver(
            forName: Self.showEditorNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.openEditor() }

        model.onChange = { [weak self] in self?.monitor.update(snippets: $0) }
        monitor.update(snippets: model.snippets)
        monitor.isEnabled = enabled
        monitor.onStatusChange = { [weak self] _ in self?.updateIcon() }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        updateIcon()

        if !AXIsProcessTrusted() {
            requestAccessibility()
        }
        monitor.start()

        // First launch: show the editor so there's something to do.
        if model.snippets.isEmpty { openEditor() }
    }

    /// Opening the app again (Spotlight, Finder, Dock, `open`) while it's running shows the editor,
    /// since a menu-bar app otherwise has nothing visible to bring forward.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openEditor()
        return true
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let header = NSMenuItem(title: "QuickType · \(model.snippets.filter(\.enabled).count) active snippets",
                                action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        if !AXIsProcessTrusted() {
            menu.addItem(.separator())
            menu.addItem(item("⚠️ Grant Accessibility Access…", #selector(requestAccessibilityAction)))
        }

        menu.addItem(.separator())
        let toggle = item("Expansion Enabled", #selector(toggleEnabled), key: "")
        toggle.state = enabled ? .on : .off
        menu.addItem(toggle)
        menu.addItem(item("Edit Snippets…", #selector(openEditorAction), key: ","))
        menu.addItem(item("Show Snippets File in Finder", #selector(revealFile)))
        menu.addItem(item("Reload Snippets from Disk", #selector(reloadSnippets)))

        menu.addItem(.separator())
        let login = item("Start at Login", #selector(toggleLogin))
        login.state = LoginItem.isEnabled ? .on : .off
        menu.addItem(login)
        menu.addItem(item("Quit QuickType", #selector(quit), key: "q"))
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = self
        return i
    }

    private func updateIcon() {
        guard let button = statusItem?.button else { return }
        let active = enabled && monitor.isRunning
        let name = active ? "keyboard.badge.ellipsis" : "keyboard"
        let image = NSImage(systemSymbolName: name, accessibilityDescription: "QuickType")
            ?? NSImage(systemSymbolName: "keyboard", accessibilityDescription: "QuickType")
        image?.isTemplate = true
        button.image = image
        button.appearsDisabled = !active
        button.toolTip = !monitor.isRunning ? "QuickType: waiting for Accessibility permission"
            : enabled ? "QuickType: on" : "QuickType: paused"
    }

    // MARK: Actions

    @objc private func toggleEnabled() { enabled.toggle() }

    @objc private func openEditorAction() { openEditor() }

    private func openEditor() {
        if editorWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: EditorView(model: model, state: EditorState())))
            window.title = "QuickType Snippets"
            window.setContentSize(NSSize(width: 720, height: 460))
            window.isReleasedWhenClosed = false
            window.center()
            editorWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        editorWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func revealFile() {
        let url = model.store.fileURL
        if !FileManager.default.fileExists(atPath: url.path) { try? model.store.save(model.snippets) }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    @objc private func reloadSnippets() { model.reload() }

    @objc private func toggleLogin() {
        do { try LoginItem.setEnabled(!LoginItem.isEnabled) } catch {
            alert("Couldn't change login setting", error.localizedDescription)
        }
    }

    @objc private func requestAccessibilityAction() {
        requestAccessibility()
        // Jump straight to Privacy & Security → Accessibility. If QuickType is listed there but
        // still doesn't work (e.g. after a signing change), remove it with − and add it again.
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private func requestAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    @objc private func quit() { NSApp.terminate(nil) }

    private func alert(_ title: String, _ text: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        NSApp.activate(ignoringOtherApps: true)
        a.runModal()
    }
}
