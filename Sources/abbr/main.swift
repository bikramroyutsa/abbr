import AppKit

// Developer aid: `abbr --snapshot-bar out.png` / `--snapshot-editor out.png` render sample UI
// to a PNG and exit, so its look can be checked without typing anywhere.
if let i = CommandLine.arguments.firstIndex(of: "--snapshot-bar"), i + 1 < CommandLine.arguments.count {
    MainActor.assumeIsolated { SnapshotTool.renderBar(to: CommandLine.arguments[i + 1]) }
    exit(0)
}
if let i = CommandLine.arguments.firstIndex(of: "--snapshot-editor"), i + 1 < CommandLine.arguments.count {
    MainActor.assumeIsolated { SnapshotTool.renderEditor(to: CommandLine.arguments[i + 1]) }
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory) // menu bar only, no Dock icon
app.run()
