import AppKit

/// Layout constants shared by the hex view, its toolbar and preferences.
enum HexLayout {
    static let bytesPerRowOptions = [8, 16, 32]
    static let defaultBytesPerRow = 16
    static let groupSize = 8

    static func normalizedBytesPerRow(_ value: Int) -> Int {
        bytesPerRowOptions.contains(value) ? value : defaultBytesPerRow
    }
}

enum Prefs {
    private static let defaults = UserDefaults.standard

    static let didChangeNotification = Notification.Name("NppMacPreferencesDidChange")

    private static func notify() {
        NotificationCenter.default.post(name: didChangeNotification, object: nil)
    }

    static var fontName: String {
        get { defaults.string(forKey: "fontName") ?? "" }
        set { defaults.set(newValue, forKey: "fontName"); notify() }
    }

    static var fontSize: CGFloat {
        get {
            let value = defaults.double(forKey: "fontSize")
            return value > 0 ? CGFloat(value) : 13
        }
        set { defaults.set(Double(newValue), forKey: "fontSize"); notify() }
    }

    static var tabWidth: Int {
        get {
            let value = defaults.integer(forKey: "tabWidth")
            return value > 0 ? value : 4
        }
        set { defaults.set(newValue, forKey: "tabWidth"); notify() }
    }

    static var useSpaces: Bool {
        get { defaults.object(forKey: "useSpaces") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "useSpaces"); notify() }
    }

    static var autoIndent: Bool {
        get { defaults.object(forKey: "autoIndent") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "autoIndent"); notify() }
    }

    static var wordWrap: Bool {
        get { defaults.object(forKey: "wordWrap") as? Bool ?? false }
        set { defaults.set(newValue, forKey: "wordWrap"); notify() }
    }

    static var showLineNumbers: Bool {
        get { defaults.object(forKey: "showLineNumbers") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "showLineNumbers"); notify() }
    }

    static var highlightCurrentLine: Bool {
        get { defaults.object(forKey: "highlightCurrentLine") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "highlightCurrentLine"); notify() }
    }

    static var showInvisibles: Bool {
        get { defaults.object(forKey: "showInvisibles") as? Bool ?? false }
        set { defaults.set(newValue, forKey: "showInvisibles"); notify() }
    }

    static var showEOL: Bool {
        get { defaults.object(forKey: "showEOL") as? Bool ?? false }
        set { defaults.set(newValue, forKey: "showEOL"); notify() }
    }

    static var themeMode: String {
        get { defaults.string(forKey: "themeMode") ?? "system" }
        set { defaults.set(newValue, forKey: "themeMode"); notify() }
    }

    static var defaultEncodingName: String {
        get { defaults.string(forKey: "defaultEncoding") ?? TextEncoding.utf8.name }
        set { defaults.set(newValue, forKey: "defaultEncoding"); notify() }
    }

    static var defaultLineEnding: LineEnding {
        get {
            if let raw = defaults.string(forKey: "defaultLineEnding"),
               let value = LineEnding(rawValue: raw) {
                return value
            }
            return .lf
        }
        set { defaults.set(newValue.rawValue, forKey: "defaultLineEnding"); notify() }
    }

    static var hexBytesPerRow: Int {
        get {
            let value = defaults.integer(forKey: "hexBytesPerRow")
            return HexLayout.bytesPerRowOptions.contains(value) ? value : HexLayout.defaultBytesPerRow
        }
        set {
            let value = HexLayout.normalizedBytesPerRow(newValue)
            guard value != hexBytesPerRow else { return }
            defaults.set(value, forKey: "hexBytesPerRow")
            notify()
        }
    }

    static var restoreSession: Bool {
        get { defaults.object(forKey: "restoreSession") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "restoreSession"); notify() }
    }

    static var recentFiles: [String] {
        get { defaults.stringArray(forKey: "recentFiles") ?? [] }
        set { defaults.set(newValue, forKey: "recentFiles") }
    }

    static func addRecentFile(_ url: URL) {
        var files = recentFiles
        files.removeAll { $0 == url.path }
        files.insert(url.path, at: 0)
        if files.count > 15 { files = Array(files.prefix(15)) }
        recentFiles = files
    }

    static var editorFont: NSFont {
        if !fontName.isEmpty, let font = NSFont(name: fontName, size: fontSize) {
            return font
        }
        return NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
    }

    static var editorFontDescriptorName: String {
        let font = editorFont
        return font.fontName
    }

    static func monospacedFamilies() -> [String] {
        let manager = NSFontManager.shared
        var families = manager.availableFontFamilies.filter { family in
            if let font = NSFont(name: family, size: 12) {
                return font.isFixedPitch
            }
            return false
        }
        families.sort()
        families.insert("System Monospaced", at: 0)
        return families
    }
}
