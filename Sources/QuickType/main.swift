import AppKit

// Developer aid: `QuickType --snapshot-bar out.png` renders the suggestion bar with sample
// data to a PNG and exits, so its look can be checked without typing anywhere.
if let i = CommandLine.arguments.firstIndex(of: "--snapshot-bar"), i + 1 < CommandLine.arguments.count {
    MainActor.assumeIsolated { SnapshotTool.renderBar(to: CommandLine.arguments[i + 1]) }
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory) // menu bar only, no Dock icon
app.run()
