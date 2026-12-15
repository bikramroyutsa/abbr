import AppKit
import SwiftUI

/// Colours for the suggestion bar, taken from the Proyash brand:
/// the mascot artwork's greens, the logo's cream "tablet screen", and the Proyash app's
/// dark palette (lib/core/theme/colors.dart) for dark mode.
struct ProyashTheme {
    let screen: Color        // bar background (the tablet "screen")
    let frame: Color         // tablet frame around the bar
    let cameraDot: Color     // the little dot on the frame's right edge, as in the logo
    let chip: Color          // unselected chip background
    let chipText: Color
    let chipTyped: Color     // the already-typed part of an abbreviation
    let selectedFrom: Color  // selected chip gradient
    let selectedTo: Color
    let hint: Color
    let keycap: Color
    let paw: Color

    // Mascot artwork colours
    static let catGreen = Color(hex: 0x109B34)
    static let catLight = Color(hex: 0x88C055)
    static let catOlive = Color(hex: 0x659738)
    static let catStripe = Color(hex: 0x1D6C35)

    static let light = ProyashTheme(
        screen: Color(hex: 0xFDF8E1),
        frame: catLight,
        cameraDot: catStripe,
        chip: catLight.opacity(0.22),
        chipText: Color(hex: 0x0A1A12),
        chipTyped: catOlive,
        selectedFrom: catGreen,
        selectedTo: catStripe,
        hint: catOlive,
        keycap: catLight.opacity(0.3),
        paw: catGreen)

    static let dark = ProyashTheme(
        screen: Color(hex: 0x0D1E17),      // app surface
        frame: Color(hex: 0x3B6B2A),       // mascot light green, dimmed for dark mode
        cameraDot: catLight,
        chip: Color(hex: 0x0E3023),        // app accentDark
        chipText: Color(hex: 0xE0EAE3),    // app foreground
        chipTyped: Color(hex: 0x8B9B92),   // app mutedForeground
        selectedFrom: Color(hex: 0x2FAE5C), // app accent, deepened for white text
        selectedTo: Color(hex: 0x16773A),
        hint: Color(hex: 0x8B9B92),
        keycap: Color(hex: 0x11231C),      // app border
        paw: Color(hex: 0x3CD070))

    static func current(_ scheme: ColorScheme) -> ProyashTheme { scheme == .dark ? dark : light }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

/// The Proyash cat, split into two layers (see scripts/make-mascot-assets.py):
/// the whole cat drawn behind the bar, and its front paws drawn on top of the bar's frame.
enum Mascot {
    static let peek = load("mascot-peek")
    static let paws = load("mascot-paws")

    private static func load(_ name: String) -> NSImage? {
        if let url = Bundle.main.url(forResource: name, withExtension: "png"),
           let image = NSImage(contentsOf: url) { return image }
        // Running from `swift build` output (e.g. --snapshot-bar): use the repo's Resources/.
        let dev = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Resources/\(name).png")
        return NSImage(contentsOf: dev)
    }
}
