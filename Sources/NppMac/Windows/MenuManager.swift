import AppKit

final class MenuManager: NSObject, NSMenuDelegate {

    static var shared: MenuManager?

    weak var appDelegate: AppDelegate?
    weak var windowController: MainWindowController?

    private var recentMenu: NSMenu!
    private var macroMenu: NSMenu!
    private var languageMenu: NSMenu!
    private var themeMenu: NSMenu!
    private var savedMacrosMenu: NSMenu!
    private var windowMenu: NSMenu!

    private func key(_ code: UInt32) -> String {
        String(Character(UnicodeScalar(code)!))
    }
    private var upArrow: String { key(0xF700) }
    private var downArrow: String { key(0xF701) }
    private var f2Key: String { key(0xF705) }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector?, key: String = "",
                     mods: NSEvent.ModifierFlags = [.command], target: AnyObject? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        if !key.isEmpty { item.keyEquivalentModifierMask = mods }
        item.target = target
        menu.addItem(item)
        return item
    }

    private func submenu(_ parent: NSMenu, _ title: String, delegate: NSMenuDelegate? = nil) -> NSMenu {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let menu = NSMenu(title: title)
        menu.delegate = delegate
        item.submenu = menu
        parent.addItem(item)
        return menu
    }

    private func dynamicSubmenuItem(_ menu: NSMenu, _ title: String, _ selector: Selector, _ represented: AnyObject?) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
        item.target = windowController
        item.representedObject = represented
        menu.addItem(item)
        return item
    }

    // MARK: - Install

    func install() {
        MenuManager.shared = self
        let main = NSMenu(title: "Main")

        // Application menu
        let appItem = NSMenuItem(title: "NppMac", action: nil, keyEquivalent: "")
        main.addItem(appItem)
        let appMenu = NSMenu(title: "NppMac")
        appItem.submenu = appMenu
        add(appMenu, L10n.t("About NppMac"), #selector(AppDelegate.showAbout(_:)), target: appDelegate)
        appMenu.addItem(.separator())
        add(appMenu, L10n.t("Preferences…"), #selector(MainWindowController.showPreferencesAction(_:)), key: ",", mods: [.command])
        appMenu.addItem(.separator())
        let servicesItem = NSMenuItem(title: L10n.t("Services"), action: nil, keyEquivalent: "")
        let servicesMenu = NSMenu(title: L10n.t("Services"))
        servicesItem.submenu = servicesMenu
        appMenu.addItem(servicesItem)
        NSApp.servicesMenu = servicesMenu
        appMenu.addItem(.separator())
        add(appMenu, L10n.t("Hide NppMac"), #selector(NSApplication.hide(_:)), key: "h", target: NSApp)
        let hideOthers = add(appMenu, L10n.t("Hide Others"), #selector(NSApplication.hideOtherApplications(_:)), key: "h", mods: [.command, .option], target: NSApp)
        hideOthers.isEnabled = true
        add(appMenu, L10n.t("Show All"), #selector(NSApplication.unhideAllApplications(_:)), target: NSApp)
        appMenu.addItem(.separator())
        add(appMenu, L10n.t("Quit NppMac"), #selector(NSApplication.terminate(_:)), key: "q", target: NSApp)

        // File
        let fileMenu = NSMenu(title: L10n.t("File"))
        let fileItem = NSMenuItem(title: L10n.t("File"), action: nil, keyEquivalent: ""); main.addItem(fileItem); fileItem.submenu = fileMenu
        add(fileMenu, L10n.t("New"), #selector(MainWindowController.newDocumentAction(_:)), key: "n")
        add(fileMenu, L10n.t("Open…"), #selector(MainWindowController.openDocumentAction(_:)), key: "o")
        recentMenu = submenu(fileMenu, L10n.t("Open Recent"), delegate: self)
        fileMenu.addItem(.separator())
        add(fileMenu, L10n.t("Close Tab"), #selector(MainWindowController.closeCurrentTab(_:)), key: "w")
        add(fileMenu, L10n.t("Close All Tabs"), #selector(MainWindowController.closeAllTabs(_:)), key: "w", mods: [.command, .shift])
        fileMenu.addItem(.separator())
        add(fileMenu, L10n.t("Save"), #selector(MainWindowController.saveDocumentAction(_:)), key: "s")
        add(fileMenu, L10n.t("Save As…"), #selector(MainWindowController.saveDocumentAsAction(_:)), key: "s", mods: [.command, .shift])
        add(fileMenu, L10n.t("Save a Copy…"), #selector(MainWindowController.saveACopyAction(_:)))
        add(fileMenu, L10n.t("Save All"), #selector(MainWindowController.saveAllDocumentsAction(_:)), key: "s", mods: [.command, .option])
        fileMenu.addItem(.separator())
        add(fileMenu, L10n.t("Reload from Disk"), #selector(MainWindowController.reloadDocumentAction(_:)), key: "r")
        fileMenu.addItem(.separator())
        add(fileMenu, L10n.t("Print…"), #selector(MainWindowController.printDocumentAction(_:)), key: "p")

        // Edit
        let editMenu = NSMenu(title: L10n.t("Edit"))
        let editItem = NSMenuItem(title: L10n.t("Edit"), action: nil, keyEquivalent: ""); main.addItem(editItem); editItem.submenu = editMenu
        add(editMenu, L10n.t("Undo"), #selector(MainWindowController.undoAction(_:)), key: "z")
        add(editMenu, L10n.t("Redo"), #selector(MainWindowController.redoAction(_:)), key: "z", mods: [.command, .shift])
        editMenu.addItem(.separator())
        add(editMenu, L10n.t("Cut"), #selector(NSText.cut(_:)), key: "x")
        add(editMenu, L10n.t("Copy"), #selector(NSText.copy(_:)), key: "c")
        add(editMenu, L10n.t("Paste"), #selector(NSText.paste(_:)), key: "v")
        add(editMenu, L10n.t("Delete"), #selector(NSText.delete(_:)))
        add(editMenu, L10n.t("Select All"), #selector(NSText.selectAll(_:)), key: "a")
        editMenu.addItem(.separator())
        add(editMenu, L10n.t("Duplicate Line"), #selector(MainWindowController.duplicateLineAction(_:)), key: "d")
        add(editMenu, L10n.t("Delete Line"), #selector(MainWindowController.deleteLineAction(_:)), key: "k", mods: [.command, .shift])
        add(editMenu, L10n.t("Move Line Up"), #selector(MainWindowController.moveLineUpAction(_:)), key: upArrow, mods: [.command, .option])
        add(editMenu, L10n.t("Move Line Down"), #selector(MainWindowController.moveLineDownAction(_:)), key: downArrow, mods: [.command, .option])
        editMenu.addItem(.separator())
        add(editMenu, L10n.t("Indent"), #selector(MainWindowController.indentAction(_:)), key: "]")
        add(editMenu, L10n.t("Outdent"), #selector(MainWindowController.outdentAction(_:)), key: "[")
        add(editMenu, L10n.t("Toggle Comment"), #selector(MainWindowController.toggleCommentAction(_:)), key: "/")
        add(editMenu, L10n.t("Format Source Code"), #selector(MainWindowController.formatSourceCodeAction(_:)), key: "f", mods: [.control, .shift])
        editMenu.addItem(.separator())
        add(editMenu, L10n.t("Uppercase"), #selector(MainWindowController.uppercaseAction(_:)), key: "u", mods: [.command, .shift])
        add(editMenu, L10n.t("Lowercase"), #selector(MainWindowController.lowercaseAction(_:)), key: "u")
        add(editMenu, L10n.t("Invert Case"), #selector(MainWindowController.invertCaseAction(_:)))
        editMenu.addItem(.separator())
        add(editMenu, L10n.t("Sort Lines Ascending"), #selector(MainWindowController.sortLinesAscendingAction(_:)))
        add(editMenu, L10n.t("Sort Lines Descending"), #selector(MainWindowController.sortLinesDescendingAction(_:)))
        add(editMenu, L10n.t("Trim Trailing Whitespace"), #selector(MainWindowController.trimTrailingWhitespaceAction(_:)))
        add(editMenu, L10n.t("Join Lines"), #selector(MainWindowController.joinLinesAction(_:)), key: "j")
        editMenu.addItem(.separator())
        add(editMenu, L10n.t("Word Completion"), #selector(MainWindowController.completeWordAction(_:)), key: " ", mods: [.control])
        add(editMenu, L10n.t("Copy Full Path"), #selector(MainWindowController.copyFullPathAction(_:)))
        add(editMenu, L10n.t("Copy File Name"), #selector(MainWindowController.copyFileNameAction(_:)))

        // Search
        let searchMenu = NSMenu(title: L10n.t("Search"))
        let searchItem = NSMenuItem(title: L10n.t("Search"), action: nil, keyEquivalent: ""); main.addItem(searchItem); searchItem.submenu = searchMenu
        add(searchMenu, L10n.t("Find…"), #selector(MainWindowController.showFind(_:)), key: "f")
        add(searchMenu, L10n.t("Find Next"), #selector(MainWindowController.findNextAction(_:)), key: "g")
        add(searchMenu, L10n.t("Find Previous"), #selector(MainWindowController.findPreviousAction(_:)), key: "g", mods: [.command, .shift])
        add(searchMenu, L10n.t("Replace…"), #selector(MainWindowController.showReplace(_:)), key: "f", mods: [.command, .option])
        add(searchMenu, L10n.t("Find in Files…"), #selector(MainWindowController.findInFilesAction(_:)), key: "f", mods: [.command, .shift])
        searchMenu.addItem(.separator())
        add(searchMenu, L10n.t("Go to Line…"), #selector(MainWindowController.goToLineAction(_:)), key: "l")
        add(searchMenu, L10n.t("Go to Matching Brace"), #selector(MainWindowController.matchingBraceAction(_:)), key: "b")
        searchMenu.addItem(.separator())
        let bookmarksMenu = submenu(searchMenu, L10n.t("Bookmarks"))
        add(bookmarksMenu, L10n.t("Toggle Bookmark"), #selector(MainWindowController.toggleBookmarkAction(_:)), key: f2Key)
        add(bookmarksMenu, L10n.t("Next Bookmark"), #selector(MainWindowController.nextBookmarkAction(_:)), key: f2Key, mods: [])
        add(bookmarksMenu, L10n.t("Previous Bookmark"), #selector(MainWindowController.previousBookmarkAction(_:)), key: f2Key, mods: [.shift])
        add(bookmarksMenu, L10n.t("Clear All Bookmarks"), #selector(MainWindowController.clearBookmarksAction(_:)))

        // View
        let viewMenu = NSMenu(title: L10n.t("View"))
        let viewItem = NSMenuItem(title: L10n.t("View"), action: nil, keyEquivalent: ""); main.addItem(viewItem); viewItem.submenu = viewMenu
        add(viewMenu, L10n.t("Zoom In"), #selector(MainWindowController.zoomInAction(_:)), key: "=")
        add(viewMenu, L10n.t("Zoom Out"), #selector(MainWindowController.zoomOutAction(_:)), key: "-")
        add(viewMenu, L10n.t("Reset Zoom"), #selector(MainWindowController.resetZoomAction(_:)), key: "0")
        viewMenu.addItem(.separator())
        add(viewMenu, L10n.t("Word Wrap"), #selector(MainWindowController.toggleWordWrapAction(_:)), key: "w", mods: [.command, .option])
        add(viewMenu, L10n.t("Show Line Numbers"), #selector(MainWindowController.toggleLineNumbersAction(_:)))
        add(viewMenu, L10n.t("Show Whitespace and Tab"), #selector(MainWindowController.toggleInvisiblesAction(_:)))
        add(viewMenu, L10n.t("Show End of Line"), #selector(MainWindowController.toggleEOLAction(_:)))
        add(viewMenu, L10n.t("Highlight Current Line"), #selector(MainWindowController.toggleHighlightCurrentLineAction(_:)))
        viewMenu.addItem(.separator())
        add(viewMenu, L10n.t("Hex View"), #selector(MainWindowController.toggleHexViewAction(_:)), key: "h", mods: [.command, .shift])
        viewMenu.addItem(.separator())
        themeMenu = submenu(viewMenu, L10n.t("Theme"), delegate: self)
        viewMenu.addItem(.separator())
        add(viewMenu, L10n.t("Enter Full Screen"), #selector(MainWindowController.toggleFullScreenAction(_:)), key: "f", mods: [.command, .control])
        add(viewMenu, L10n.t("Always on Top"), #selector(MainWindowController.toggleAlwaysOnTopAction(_:)))

        // Encoding
        let encodingMenu = NSMenu(title: L10n.t("Encoding"))
        let encodingItem = NSMenuItem(title: L10n.t("Encoding"), action: nil, keyEquivalent: ""); main.addItem(encodingItem); encodingItem.submenu = encodingMenu
        for encoding in TextEncoding.all {
            let item = add(encodingMenu, encoding.name, #selector(MainWindowController.setEncodingAction(_:)))
            item.representedObject = encoding.name
        }
        encodingMenu.addItem(.separator())
        let reloadEncodings = submenu(encodingMenu, L10n.t("Reload with Encoding"))
        for encoding in TextEncoding.all {
            let item = add(reloadEncodings, encoding.name, #selector(MainWindowController.reloadWithEncodingAction(_:)))
            item.representedObject = encoding.name
        }
        encodingMenu.addItem(.separator())
        let lineEndings = submenu(encodingMenu, L10n.t("Line Endings"))
        for ending in LineEnding.allCases {
            let item = add(lineEndings, ending.longName, #selector(MainWindowController.changeLineEndingAction(_:)))
            item.representedObject = ending.rawValue
        }

        // Language
        let languageItem = NSMenuItem(title: L10n.t("Language"), action: nil, keyEquivalent: "")
        main.addItem(languageItem)
        languageMenu = NSMenu(title: L10n.t("Language"))
        languageMenu.delegate = self
        languageItem.submenu = languageMenu

        // Macro
        let macroItem = NSMenuItem(title: L10n.t("Macro"), action: nil, keyEquivalent: "")
        main.addItem(macroItem)
        macroMenu = NSMenu(title: L10n.t("Macro"))
        macroMenu.delegate = self
        macroItem.submenu = macroMenu

        // Window
        windowMenu = NSMenu(title: L10n.t("Window"))
        let windowItem = NSMenuItem(title: L10n.t("Window"), action: nil, keyEquivalent: ""); main.addItem(windowItem); windowItem.submenu = windowMenu
        add(windowMenu, L10n.t("Next Tab"), #selector(MainWindowController.nextTabAction(_:)), key: "\t", mods: [.control])
        add(windowMenu, L10n.t("Previous Tab"), #selector(MainWindowController.previousTabAction(_:)), key: "\t", mods: [.control, .shift])
        windowMenu.addItem(.separator())
        add(windowMenu, L10n.t("Minimize"), #selector(NSWindow.performMiniaturize(_:)), key: "m")
        add(windowMenu, L10n.t("Zoom"), #selector(NSWindow.performZoom(_:)))
        windowMenu.addItem(.separator())
        add(windowMenu, L10n.t("Bring All to Front"), #selector(NSApplication.arrangeInFront(_:)), target: NSApp)
        NSApp.windowsMenu = windowMenu

        // Help
        let helpMenu = NSMenu(title: L10n.t("Help"))
        let helpItem = NSMenuItem(title: L10n.t("Help"), action: nil, keyEquivalent: ""); main.addItem(helpItem); helpItem.submenu = helpMenu
        add(helpMenu, L10n.t("Keyboard Shortcuts"), #selector(AppDelegate.showShortcuts(_:)), key: "/", mods: [.command, .option], target: appDelegate)
        add(helpMenu, L10n.t("About NppMac"), #selector(AppDelegate.showAbout(_:)), target: appDelegate)

        NSApp.mainMenu = main
        assignTargets(in: main)
        refreshRecent()
    }

    /// Routes the main-window actions explicitly to the main window controller so they keep
    /// working while a utility window (Preferences, Find in Files) is key. The exceptions
    /// stay in the responder chain: ⌘W / Undo / Redo act on whichever window is focused.
    private func assignTargets(in menu: NSMenu) {
        guard let wc = windowController else { return }
        let responderActions: Set<Selector> = [
            #selector(MainWindowController.closeCurrentTab(_:)),
            #selector(MainWindowController.undoAction(_:)),
            #selector(MainWindowController.redoAction(_:))
        ]
        for item in menu.items {
            if let submenu = item.submenu {
                assignTargets(in: submenu)
            } else if let action = item.action, item.target == nil, !responderActions.contains(action),
                      wc.responds(to: action) {
                item.target = wc
            }
        }
    }

    // MARK: - Dynamic menus

    func refreshRecent() {
        guard recentMenu != nil else { return }
        recentMenu.removeAllItems()
        let files = Prefs.recentFiles
        if files.isEmpty {
            let item = NSMenuItem(title: L10n.t("No Recent Files"), action: nil, keyEquivalent: "")
            item.isEnabled = false
            recentMenu.addItem(item)
        } else {
            for path in files {
                let title = (path as NSString).abbreviatingWithTildeInPath
                let item = dynamicSubmenuItem(recentMenu, title, #selector(MainWindowController.openRecentAction(_:)), path as NSString)
                item.toolTip = path
            }
            recentMenu.addItem(.separator())
            let clear = NSMenuItem(title: L10n.t("Clear Menu"), action: #selector(clearRecentMenu(_:)), keyEquivalent: "")
            clear.target = self
            recentMenu.addItem(clear)
        }
    }

    @objc private func clearRecentMenu(_ sender: Any?) {
        Prefs.recentFiles = []
        refreshRecent()
    }

    func refreshMacros() {
        // The macro menu is rebuilt lazily when opened.
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        if menu === recentMenu {
            refreshRecent()
        } else if menu === languageMenu {
            rebuildLanguageMenu()
        } else if menu === themeMenu {
            rebuildThemeMenu()
        } else if menu === macroMenu {
            rebuildMacroMenu()
        }
    }

    private func rebuildLanguageMenu() {
        languageMenu.removeAllItems()
        for language in Language.allCases {
            if language == .plainText { continue }
            let item = dynamicSubmenuItem(languageMenu, language.title, #selector(MainWindowController.selectLanguageAction(_:)), language.rawValue as NSString)
            if let current = windowController?.activeDocument?.language, current == language {
                item.state = .on
            }
        }
        languageMenu.addItem(.separator())
        let plain = dynamicSubmenuItem(languageMenu, Language.plainText.title, #selector(MainWindowController.selectLanguageAction(_:)), Language.plainText.rawValue as NSString)
        if windowController?.activeDocument?.language == .plainText { plain.state = .on }
    }

    private func rebuildThemeMenu() {
        themeMenu.removeAllItems()
        for mode in ThemeMode.allCases {
            let item = dynamicSubmenuItem(themeMenu, mode.title, #selector(MainWindowController.setThemeAction(_:)), mode.rawValue as NSString)
            if Prefs.themeMode == mode.rawValue { item.state = .on }
        }
    }

    private func rebuildMacroMenu() {
        macroMenu.removeAllItems()
        let recording = MacroManager.shared.isRecording
        add(macroMenu, L10n.t(recording ? "Stop Recording" : "Start Recording"), #selector(MainWindowController.toggleMacroRecordingAction(_:)), key: "r", mods: [.command, .shift])
        add(macroMenu, L10n.t("Play Current Macro"), #selector(MainWindowController.playMacroAction(_:)), key: "p", mods: [.command, .shift])
        add(macroMenu, L10n.t("Save Current Macro…"), #selector(MainWindowController.saveMacroAction(_:)))
        macroMenu.addItem(.separator())
        let macros = MacroManager.shared.savedMacros()
        if macros.isEmpty {
            let item = NSMenuItem(title: L10n.t("No Saved Macros"), action: nil, keyEquivalent: "")
            item.isEnabled = false
            macroMenu.addItem(item)
        } else {
            for url in macros {
                let item = dynamicSubmenuItem(macroMenu, url.deletingPathExtension().lastPathComponent, #selector(MainWindowController.runSavedMacroAction(_:)), url as NSURL)
                if recording || windowController?.activeDocument?.isHexMode == true {
                    item.isEnabled = false
                }
            }
        }
        if let last = windowController?.lastMacro {
            macroMenu.addItem(.separator())
            let steps = last.steps.count
            let info = NSMenuItem(title: L10n.f("Current macro: %d step", steps), action: nil, keyEquivalent: "")
            if steps != 1 {
                // Plural form uses its own dictionary entry.
                info.title = L10n.f("Current macro: %d steps", steps)
            }
            info.isEnabled = false
            macroMenu.addItem(info)
        }
    }
}
