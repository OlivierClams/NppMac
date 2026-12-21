import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {

    private(set) var windowController: MainWindowController!
    private(set) var shortcutsWindowController: ShortcutsWindowController?
    private var menuManager: MenuManager!
    private var pendingOpenURLs: [URL] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        Theme.applyAppearance()

        windowController = MainWindowController()
        menuManager = MenuManager()
        menuManager.appDelegate = self
        menuManager.windowController = windowController
        menuManager.install()

        windowController.showWindow(nil)
        windowController.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        // Command line: NppMac [--hex] [--find] [--snapshot out.png] [files...]
        var hexMode = false
        var showFind = false
        var showShortcutsWindow = false
        var snapshotPath: String?
        var cliURLs: [URL] = []
        let arguments = Array(CommandLine.arguments.dropFirst())
        var index = 0
        while index < arguments.count {
            let argument = arguments[index]
            if argument == "--hex" {
                hexMode = true
            } else if argument == "--find" {
                showFind = true
            } else if argument == "--shortcuts" {
                showShortcutsWindow = true
            } else if argument == "--invisibles" {
                Prefs.showInvisibles = true
                Prefs.showEOL = true
            } else if argument == "--wrap" {
                Prefs.wordWrap = true
            } else if argument == "--light" {
                Prefs.themeMode = "light"
            } else if argument == "--dark" {
                Prefs.themeMode = "dark"
            } else if argument == "--snapshot", index + 1 < arguments.count {
                snapshotPath = arguments[index + 1]
                index += 1
            } else if argument.hasPrefix("-") {
                // ignore unknown options
            } else {
                cliURLs.append(URL(fileURLWithPath: argument))
            }
            index += 1
        }
        let urls = pendingOpenURLs + cliURLs
        pendingOpenURLs.removeAll()

        if urls.isEmpty {
            windowController.restoreSession()
        } else {
            windowController.discardActiveUntitledTab()
            windowController.open(urls: urls)
            if hexMode {
                for editor in windowController.editors where editor.document.url != nil {
                    editor.setHexMode(true)
                }
            }
        }
        if showFind { windowController.showFind(nil) }
        if showShortcutsWindow { showShortcuts(nil) }

        if let snapshotPath {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                if showFind, let editor = self?.windowController.activeEditor, !editor.document.isHexMode,
                   editor.textView.selectedRange().length == 0 {
                    self?.windowController.findBar.setQuery("greet")
                    self?.windowController.refreshFindHighlights()
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                    let target = self?.shortcutsWindowController?.window ?? self?.windowController.window
                    AppDelegate.writeSnapshot(of: target, to: snapshotPath)
                    exit(0)
                }
            }
        }
    }

    private typealias WindowImageFn = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?

    /// Renders the window's content view into a PNG (used for visual verification).
    private static func writeSnapshot(of window: NSWindow?, to path: String) {
        guard let window, let view = window.contentView else { return }
        // Prefer capturing the real composited window (correct dark-mode controls, title bar).
        if let handle = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_LAZY),
           let symbol = dlsym(handle, "CGWindowListCreateImage") {
            let fn = unsafeBitCast(symbol, to: WindowImageFn.self)
            // kCGWindowListOptionIncludingWindow = 1 << 3, kCGWindowImageBoundsIgnoreFraming = 1 << 0
            if let image = fn(.null, 1 << 3, UInt32(window.windowNumber), 1 << 0)?.takeRetainedValue() {
                let rep = NSBitmapImageRep(cgImage: image)
                if let data = rep.representation(using: .png, properties: [:]) {
                    try? data.write(to: URL(fileURLWithPath: path))
                    print("Snapshot written to \(path) (\(image.width)x\(image.height))")
                    return
                }
            }
        }
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: path))
            print("Snapshot written to \(path) (\(Int(rep.pixelsWide))x\(Int(rep.pixelsHigh)))")
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if let windowController, windowController.isWindowLoaded, windowController.window != nil {
            windowController.discardActiveUntitledTab()
            windowController.open(urls: urls)
        } else {
            pendingOpenURLs.append(contentsOf: urls)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let windowController else { return .terminateNow }
        let dirty = windowController.editors.map { $0.document }.filter { $0.isDirty }
        for doc in dirty {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = L10n.f("Save changes to “%@” before quitting?", doc.displayName)
            alert.informativeText = L10n.t("Your changes will be lost if you don’t save them.")
            alert.addButton(withTitle: L10n.t("Save"))
            alert.addButton(withTitle: L10n.t("Don’t Save"))
            alert.addButton(withTitle: L10n.t("Cancel"))
            let response = alert.runModal()
            if response == .alertFirstButtonReturn {
                if !windowController.saveDocument(doc) { return .terminateCancel }
            } else if response == .alertThirdButtonReturn {
                return .terminateCancel
            } else {
                doc.isDirty = false
                if doc.url == nil {
                    doc.text = ""
                    if doc.isHexMode { doc.hexData = Data() }
                }
            }
        }
        windowController.saveSessionNow()
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        windowController?.saveSessionNow()
    }

    // MARK: - App menu actions

    @objc func showAbout(_ sender: Any?) {
        let credits = NSMutableAttributedString(
            string: L10n.t("A native macOS code editor inspired by Notepad++.\nBuilt with AppKit and Swift, with a built-in hex editor."),
            attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor]
        )
        credits.addAttribute(.paragraphStyle, value: {
            let p = NSMutableParagraphStyle()
            p.alignment = .center
            return p
        }(), range: NSRange(location: 0, length: credits.length))
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: "NppMac",
            .applicationVersion: "1.0",
            .version: "1",
            .credits: credits
        ])
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func showShortcuts(_ sender: Any?) {
        if shortcutsWindowController == nil {
            shortcutsWindowController = ShortcutsWindowController()
        }
        shortcutsWindowController?.showWindow(sender)
        shortcutsWindowController?.window?.makeKeyAndOrderFront(sender)
        NSApp.activate(ignoringOtherApps: true)
    }
}
