import AppKit

enum ThemeMode: String, CaseIterable {
    case system
    case light
    case dark

    var title: String {
        switch self {
        case .system: return L10n.t("Follow System")
        case .light: return L10n.t("Light")
        case .dark: return L10n.t("Dark")
        }
    }
}

/// Dynamic colours: the concrete value follows the effective appearance
/// (which is forced when the user picks Light or Dark in preferences).
enum Theme {
    static func dynamic(dark: NSColor, light: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        }
    }

    static let background = dynamic(dark: NSColor(hex: 0x1E1F23), light: NSColor(hex: 0xFFFFFF))
    static let text = dynamic(dark: NSColor(hex: 0xD6D9E0), light: NSColor(hex: 0x1F2328))
    static let currentLine = dynamic(dark: NSColor(hex: 0x2A2C32), light: NSColor(hex: 0xF1F5FC))
    static let selection = dynamic(dark: NSColor(hex: 0x3A4A6B), light: NSColor(hex: 0xB5D5FF))

    static let gutterBackground = dynamic(dark: NSColor(hex: 0x191A1D), light: NSColor(hex: 0xF3F4F6))
    static let gutterText = dynamic(dark: NSColor(hex: 0x6B7280), light: NSColor(hex: 0x9AA0A6))
    static let gutterCurrentText = dynamic(dark: NSColor(hex: 0xE5E7EB), light: NSColor(hex: 0x1F2328))
    static let gutterSeparator = dynamic(dark: NSColor(hex: 0x2E3036), light: NSColor(hex: 0xDDDFE3))

    static let keyword = dynamic(dark: NSColor(hex: 0xC678DD), light: NSColor(hex: 0x9B2393))
    static let type = dynamic(dark: NSColor(hex: 0xE5C07B), light: NSColor(hex: 0x0B4F79))
    static let string = dynamic(dark: NSColor(hex: 0x98C379), light: NSColor(hex: 0xC41A16))
    static let number = dynamic(dark: NSColor(hex: 0xD19A66), light: NSColor(hex: 0x1C00CF))
    static let comment = dynamic(dark: NSColor(hex: 0x7F848E), light: NSColor(hex: 0x5D6C79))
    static let preprocessor = dynamic(dark: NSColor(hex: 0x56B6C2), light: NSColor(hex: 0x643820))
    static let function = dynamic(dark: NSColor(hex: 0x61AFEF), light: NSColor(hex: 0x326D74))
    static let tag = dynamic(dark: NSColor(hex: 0xE06C75), light: NSColor(hex: 0x9B2393))
    static let attribute = dynamic(dark: NSColor(hex: 0xD19A66), light: NSColor(hex: 0x815F03))
    static let constant = dynamic(dark: NSColor(hex: 0xD19A66), light: NSColor(hex: 0x9B2393))
    static let punctuation = dynamic(dark: NSColor(hex: 0xABB2BF), light: NSColor(hex: 0x3F4247))
    static let invisible = dynamic(dark: NSColor(hex: 0x5C6370), light: NSColor(hex: 0xB0B6BE))

    static let accent = NSColor.controlAccentColor
    static let bookmark = dynamic(dark: NSColor(hex: 0x4FA8FF), light: NSColor(hex: 0x0A66C2))
    static let findMatch = dynamic(dark: NSColor(hex: 0x5A4A00), light: NSColor(hex: 0xFFE58A))
    static let findCurrent = dynamic(dark: NSColor(hex: 0xB06A00), light: NSColor(hex: 0xFFB84D))

    static let tabBarBackground = dynamic(dark: NSColor(hex: 0x151619), light: NSColor(hex: 0xE7E9EE))
    static let tabInactive = dynamic(dark: NSColor(hex: 0x22242A), light: NSColor(hex: 0xDFE2E8))
    static let tabActive = background
    static let tabText = dynamic(dark: NSColor(hex: 0xB9BEC9), light: NSColor(hex: 0x4A4F58))
    static let tabActiveText = text
    static let tabHover = dynamic(dark: NSColor(hex: 0x2A2D34), light: NSColor(hex: 0xD4D8E0))
    static let tabDirty = dynamic(dark: NSColor(hex: 0xE5C07B), light: NSColor(hex: 0xB26B00))

    static let hexOffset = dynamic(dark: NSColor(hex: 0x7F8AA3), light: NSColor(hex: 0x7A8290))
    static let hexZero = dynamic(dark: NSColor(hex: 0x4B5263), light: NSColor(hex: 0xB6BCC6))
    static let hexPrintable = dynamic(dark: NSColor(hex: 0x98C379), light: NSColor(hex: 0x1F7A3A))
    static let hexNonPrintable = dynamic(dark: NSColor(hex: 0x5C6370), light: NSColor(hex: 0x9AA0A6))
    static let hexSelection = dynamic(dark: NSColor(hex: 0x3B4E73), light: NSColor(hex: 0xCFE2FF))
    static let hexHeader = dynamic(dark: NSColor(hex: 0x2A2D34), light: NSColor(hex: 0xEEF0F4))
    static let hexEdited = dynamic(dark: NSColor(hex: 0xE5C07B), light: NSColor(hex: 0xB26B00))
    static let hexSeparator = dynamic(dark: NSColor(hex: 0x2E3036), light: NSColor(hex: 0xDDE0E5))

    static func applyAppearance() {
        let mode = ThemeMode(rawValue: Prefs.themeMode) ?? .system
        switch mode {
        case .system:
            NSApp.appearance = nil
        case .light:
            NSApp.appearance = NSAppearance(named: .aqua)
        case .dark:
            NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}
