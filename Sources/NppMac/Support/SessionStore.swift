import AppKit

struct SessionTab: Codable {
    var path: String?
    var backupFile: String?
    var cursorLocation: Int
    var cursorLength: Int
    var scrollX: Double
    var scrollY: Double
    var language: String
    var encodingName: String?
    var lineEnding: String?
    var hexMode: Bool
    var dirty: Bool
}

struct SessionState: Codable {
    var tabs: [SessionTab]
    var activeIndex: Int
    var windowFrame: String?
}

enum SessionStore {
    static var baseDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("NppMac/session", isDirectory: true)
    }

    static var stateURL: URL { baseDirectory.appendingPathComponent("session.json") }

    static func save(tabs: [SessionTab], activeIndex: Int, windowFrame: NSRect) {
        let fm = FileManager.default
        let backupDirectory = baseDirectory.appendingPathComponent("backups", isDirectory: true)
        try? fm.createDirectory(at: backupDirectory, withIntermediateDirectories: true)
        let state = SessionState(tabs: tabs, activeIndex: activeIndex, windowFrame: NSStringFromRect(windowFrame))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(state) {
            try? data.write(to: stateURL, options: .atomic)
        }
    }

    static func backupURL(for fileName: String) -> URL {
        baseDirectory.appendingPathComponent("backups", isDirectory: true).appendingPathComponent(fileName)
    }

    static func resetBackups() {
        let backupDirectory = baseDirectory.appendingPathComponent("backups", isDirectory: true)
        try? FileManager.default.removeItem(at: backupDirectory)
        try? FileManager.default.createDirectory(at: backupDirectory, withIntermediateDirectories: true)
    }

    static func load() -> SessionState? {
        guard let data = try? Data(contentsOf: stateURL) else { return nil }
        return try? JSONDecoder().decode(SessionState.self, from: data)
    }

    static func clear() {
        try? FileManager.default.removeItem(at: stateURL)
        resetBackups()
    }
}
