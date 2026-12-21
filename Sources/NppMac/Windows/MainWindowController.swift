import AppKit

final class MainWindowController: NSWindowController, NSWindowDelegate, TabBarDelegate,
                                  FindReplaceDelegate, NSMenuItemValidation {

    private(set) var tabBar: TabBarView!
    private var container: NSView!
    private(set) var findBar: FindReplaceBar!
    private(set) var statusBar: StatusBarView!
    private var containerBottomToStatus: NSLayoutConstraint!
    private var containerBottomToFindBar: NSLayoutConstraint!

    private(set) var editors: [EditorViewController] = []
    private(set) var activeIndex: Int = 0
    private(set) var findBarVisible = false

    var lastMacro: MacroRecorder?
    private var sessionTimer: Timer?
    private var hexShortcutMonitor: Any?
    private var appliedLanguage = Prefs.language
    var findInFilesController: FindInFilesWindowController?
    var preferencesController: PreferencesWindowController?

    var activeEditor: EditorViewController? {
        editors.indices.contains(activeIndex) ? editors[activeIndex] : nil
    }
    var activeDocument: Document? { activeEditor?.document }

    // MARK: - Init

    convenience init() {
        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let initial = NSRect(x: screenFrame.midX - 560, y: screenFrame.midY - 370, width: 1120, height: 740)
        let win = NSWindow(contentRect: initial,
                           styleMask: [.titled, .closable, .miniaturizable, .resizable],
                           backing: .buffered, defer: false)
        win.title = "NppMac"
        win.minSize = NSSize(width: 640, height: 400)
        win.isReleasedWhenClosed = false
        win.tabbingMode = .disallowed
        win.collectionBehavior = [.fullScreenPrimary]
        self.init(window: win)
        win.delegate = self
        win.setFrameAutosaveName("NppMacMainWindow")
        setupUI()
        installHexShortcutMonitor()
        NotificationCenter.default.addObserver(self, selector: #selector(preferencesDidChange(_:)),
                                               name: Prefs.didChangeNotification, object: nil)
    }

    deinit {
        sessionTimer?.invalidate()
        if let hexShortcutMonitor { NSEvent.removeMonitor(hexShortcutMonitor) }
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Hex view shortcuts (⇧⌘H and legacy ⌥⌘H)

    /// The View > Hex View item advertises ⇧⌘H. AppKit also has the standard
    /// ⌘H "Hide" item in the application menu, and its key-equivalent matching
    /// otherwise lets ⇧⌘H hide the app. Intercepting the shortcut with a local
    /// monitor ensures ⇧⌘H toggles the hex view, while keeping the former ⌥⌘H
    /// shortcut working too.
    private func installHexShortcutMonitor() {
        hexShortcutMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.handleHexShortcut(event) else { return event }
            return nil
        }
    }

    /// Returns true when `event` is ⇧⌘H or ⌥⌘H and has been consumed. Matching
    /// events are always consumed (including key repeats) so ⇧⌘H can never fall
    /// through to the standard ⌘H "Hide" item and hide the app; the mode is only
    /// toggled on the initial key-down.
    func handleHexShortcut(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown else { return false }
        guard let win = window else { return false }
        // Leave the shortcut to other windows (Preferences, Find in Files, sheets).
        if let eventWindow = event.window, eventWindow !== win { return false }
        if let keyWindow = NSApp.keyWindow, keyWindow !== win { return false }
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        guard flags == [.command, .shift] || flags == [.command, .option] else { return false }
        guard event.charactersIgnoringModifiers?.lowercased() == "h" else { return false }
        if !event.isARepeat, activeEditor != nil, NSApp.modalWindow == nil {
            toggleHexViewAction(nil)
        }
        return true
    }

    private func setupUI() {
        guard let root = window?.contentView else { return }
        root.wantsLayer = true

        tabBar = TabBarView()
        tabBar.delegate = self

        container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false

        findBar = FindReplaceBar()
        findBar.delegate = self
        findBar.isHidden = true

        statusBar = StatusBarView()
        statusBar.onViewModeChange = { [weak self] isHex in
            guard let self, let editor = self.activeEditor,
                  editor.document.isHexMode != isHex else { return }
            editor.setHexMode(isHex)
        }
        statusBar.onEncodingChange = { [weak self] name in
            self?.applyDocumentEncoding(named: name)
        }
        statusBar.onFontFamilyChange = { [weak self] index, family in
            self?.applyEditorFontFamily(index: index, family: family)
        }
        statusBar.onFontSizeChange = { size in
            Prefs.fontSize = min(72, max(7, size))
        }
        statusBar.onDefaultLineEndingChange = { ending in
            if Prefs.defaultLineEnding != ending {
                Prefs.defaultLineEnding = ending
            }
        }
        statusBar.onFormatSourceCode = { [weak self] in
            self?.formatSourceCodeAction(nil)
        }

        root.addSubview(tabBar)
        root.addSubview(container)
        root.addSubview(findBar)
        root.addSubview(statusBar)

        containerBottomToStatus = container.bottomAnchor.constraint(equalTo: statusBar.topAnchor)
        containerBottomToFindBar = container.bottomAnchor.constraint(equalTo: findBar.topAnchor)

        NSLayoutConstraint.activate([
            tabBar.topAnchor.constraint(equalTo: root.topAnchor),
            tabBar.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            tabBar.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            tabBar.heightAnchor.constraint(equalToConstant: 36),

            container.topAnchor.constraint(equalTo: tabBar.bottomAnchor),
            container.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            container.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            containerBottomToStatus,

            findBar.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            findBar.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            findBar.bottomAnchor.constraint(equalTo: statusBar.topAnchor),

            statusBar.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            statusBar.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            statusBar.bottomAnchor.constraint(equalTo: root.bottomAnchor)
        ])
        refreshStatus()
    }

    // MARK: - Window delegate

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        for doc in editors.map({ $0.document }) where doc.isDirty {
            switch askSaveChanges(name: doc.displayName) {
            case .alertFirstButtonReturn:
                if !saveDocument(doc) { return false }
            case .alertSecondButtonReturn:
                doc.isDirty = false
            default:
                return false
            }
        }
        return true
    }

    func windowWillClose(_ notification: Notification) {
        saveSessionNow()
    }

    func windowDidResize(_ notification: Notification) {
        scheduleSessionSave()
    }

    // MARK: - Editor lifecycle

    @discardableResult
    func addEditor(document: Document, makeActive: Bool = true) -> EditorViewController {
        let editor = EditorViewController(document: document)
        editor.windowController = self
        let editorView = editor.view
        editorView.frame = container.bounds
        editorView.autoresizingMask = [.width, .height]
        editorView.isHidden = true
        container.addSubview(editorView)
        editors.append(editor)
        if makeActive {
            activeEditor?.saveCursorState()
            activateEditor(at: editors.count - 1)
        } else {
            refreshAll()
        }
        scheduleSessionSave()
        return editor
    }

    func editor(for document: Document) -> EditorViewController? {
        editors.first { $0.document === document }
    }

    func activateEditor(at index: Int) {
        guard editors.indices.contains(index) else { return }
        for (i, editor) in editors.enumerated() {
            editor.view.isHidden = (i != index)
        }
        activeIndex = index
        let editor = editors[index]
        editor.view.frame = container.bounds
        if !findBarVisible { editor.clearFindHighlights() }
        refreshAll()
        editor.applyWordWrap()
        window?.makeFirstResponder(editor.document.isHexMode ? editor.hexView : editor.textView)
    }

    func newDocument(contents: String? = nil, language: Language = .plainText) {
        activeEditor?.saveCursorState()
        let doc: Document
        if let contents {
            doc = Document(contents: contents, language: language)
        } else {
            doc = Document()
        }
        addEditor(document: doc)
    }

    func open(urls: [URL]) {
        var lastOpened: EditorViewController?
        for url in urls {
            let standardized = url.standardizedFileURL
            if let existing = editors.firstIndex(where: { $0.document.url?.standardizedFileURL == standardized }) {
                activeEditor?.saveCursorState()
                activateEditor(at: existing)
                lastOpened = editors[existing]
                continue
            }
            do {
                let doc = try Document.load(url: standardized)
                Prefs.addRecentFile(standardized)
                activeEditor?.saveCursorState()
                lastOpened = addEditor(document: doc)
                MenuManager.shared?.refreshRecent()
            } catch {
                showError(L10n.f("Could not open “%@”.", standardized.lastPathComponent),
                          informative: error.localizedDescription)
            }
        }
        if let lastOpened {
            window?.makeFirstResponder(lastOpened.document.isHexMode ? lastOpened.hexView : lastOpened.textView)
        }
        scheduleSessionSave()
    }

    // MARK: - Tab bar delegate

    func tabBar(_ tabBar: TabBarView, didSelect index: Int) {
        guard index != activeIndex, editors.indices.contains(index) else { return }
        activeEditor?.saveCursorState()
        activateEditor(at: index)
    }

    func tabBar(_ tabBar: TabBarView, didClose index: Int) {
        closeTab(at: index)
    }

    func tabBarDidRequestNewTab(_ tabBar: TabBarView) {
        newDocument()
    }

    func tabBar(_ tabBar: TabBarView, didDropFiles urls: [URL]) {
        open(urls: urls)
    }

    // MARK: - Closing

    func closeTab(at index: Int) {
        guard editors.indices.contains(index) else { return }
        let editor = editors[index]
        let doc = editor.document
        if doc.isDirty {
            let response = askSaveChanges(name: doc.displayName)
            switch response {
            case .alertFirstButtonReturn:
                if !saveDocument(doc) { return }
            case .alertSecondButtonReturn:
                break
            default:
                return
            }
        }
        if MacroManager.shared.activeRecorder?.document === doc {
            MacroManager.shared.stopRecording()
        }
        editor.view.removeFromSuperview()
        editors.remove(at: index)
        if editors.isEmpty {
            activeIndex = 0
            let fresh = Document()
            addEditor(document: fresh)
            return
        }
        var next = activeIndex
        if index < activeIndex { next -= 1 }
        if index == activeIndex { next = min(index, editors.count - 1) }
        next = clamp(next, 0, editors.count - 1)
        activeIndex = next
        activateEditor(at: next)
        scheduleSessionSave()
    }

    /// Removes the single, clean untitled tab (used when files are opened from Finder at launch).
    func discardActiveUntitledTab() {
        guard editors.count == 1, let doc = editors.first?.document, doc.isUntitled, !doc.isDirty else { return }
        editors.first?.view.removeFromSuperview()
        editors.removeAll()
        activeIndex = 0
    }

    @objc func closeCurrentTab(_ sender: Any?) {
        closeTab(at: activeIndex)
    }

    @objc func closeAllTabs(_ sender: Any?) {
        var safety = 0
        while safety < 5000 {
            safety += 1
            guard let first = editors.first else { break }
            if editors.count == 1, first.document.isUntitled, !first.document.isDirty { break }
            let beforeCount = editors.count
            let beforeFirst = first
            closeTab(at: 0)
            if editors.count == 1, editors[0].document.isUntitled, !editors[0].document.isDirty { break }
            if editors.count == beforeCount, editors.first === beforeFirst { break } // cancelled
        }
    }

    // MARK: - Saving

    @discardableResult
    func saveDocument(_ doc: Document) -> Bool {
        guard let url = doc.url else { return saveDocumentAs(doc) }
        do {
            try doc.save()
            Prefs.addRecentFile(url)
            MenuManager.shared?.refreshRecent()
            if let editor = editor(for: doc) {
                editor.hexView.baselineData = doc.originalData
                editor.hexView.needsDisplay = true
            }
            refreshAll()
            scheduleSessionSave()
            return true
        } catch {
            showError(L10n.f("Could not save “%@”.", doc.displayName), informative: error.localizedDescription)
            return false
        }
    }

    @discardableResult
    func saveDocumentAs(_ doc: Document) -> Bool {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = doc.displayName
        if let url = doc.url { panel.directoryURL = url.deletingLastPathComponent() }
        panel.canCreateDirectories = true
        panel.prompt = L10n.t("Save")
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        do {
            try doc.save(to: url)
            Prefs.addRecentFile(url)
            MenuManager.shared?.refreshRecent()
            if let editor = editor(for: doc) {
                editor.reloadTextFromDocument()
                editor.hexView.baselineData = doc.originalData
            }
            refreshAll()
            scheduleSessionSave()
            return true
        } catch {
            showError(L10n.f("Could not save “%@”.", url.lastPathComponent), informative: error.localizedDescription)
            return false
        }
    }

    // MARK: - Refresh / status

    func refreshAll() {
        refreshTabs()
        refreshWindowTitle()
        refreshStatus()
    }

    private func refreshTabs() {
        tabBar.tabs = editors.map { ($0.document.displayName, $0.document.isDirty) }
        tabBar.selectedIndex = activeIndex
    }

    private func refreshWindowTitle() {
        guard let doc = activeDocument else {
            window?.title = "NppMac"
            window?.representedURL = nil
            window?.isDocumentEdited = false
            return
        }
        window?.title = "\(doc.displayName) - NppMac"
        window?.representedURL = doc.url
        window?.isDocumentEdited = doc.isDirty
    }

    func statusDidChange() {
        refreshStatus()
    }

    func documentDidChange(_ editor: EditorViewController) {
        refreshTabs()
        refreshWindowTitle()
        refreshStatus()
        scheduleSessionSave()
    }

    func refreshStatus() {
        let family = Prefs.fontName.isEmpty ? "" : (Prefs.editorFont.familyName ?? "")
        let size = Int(round(Prefs.fontSize))
        guard let editor = activeEditor else {
            statusBar.update(left: "", center: "")
            statusBar.syncControls(encodingName: nil,
                                   defaultLineEnding: Prefs.defaultLineEnding,
                                   fontFamily: family, fontSize: size, isHexMode: nil,
                                   canFormat: false)
            return
        }
        let doc = editor.document
        if doc.isHexMode {
            let hv = editor.hexView!
            let sel = hv.selectionRange
            let position: String
            if sel.isEmpty {
                position = L10n.f("Offset: 0x%08X (%d)", hv.caret, hv.caret)
            } else {
                position = L10n.f("Sel: 0x%08X–0x%08X (%d bytes)", sel.lowerBound, sel.upperBound, sel.count)
            }
            let left = L10n.f("HEX  %@", position)
            let center = L10n.f("Size: %d bytes   Rows: %d", hv.data.count, hv.rowCount)
            statusBar.update(left: left, center: center)
            statusBar.syncControls(encodingName: doc.encoding.name,
                                   defaultLineEnding: Prefs.defaultLineEnding,
                                   fontFamily: family, fontSize: size, isHexMode: true,
                                   canFormat: false)
            return
        }
        let ns = editor.textView.string as NSString
        let selection = editor.textView.selectedRange()
        let location = min(selection.location, ns.length)
        let lineStarts = editor.lineStarts
        let line = lineNumber(for: location, lineStarts: lineStarts)
        let lineStart = lineStarts.indices.contains(line - 1) ? lineStarts[line - 1] : 0
        let column = location - lineStart + 1
        let left = L10n.f("Ln %d, Col %d   Sel %d   Pos %d", line, column, selection.length, location)
        let center = L10n.f("Length: %d   Lines: %d", ns.length, lineStarts.count)
        statusBar.update(left: left, center: center)
        statusBar.syncControls(encodingName: doc.encoding.name,
                               defaultLineEnding: Prefs.defaultLineEnding,
                               fontFamily: family, fontSize: size, isHexMode: false,
                               canFormat: SourceFormatter.isSupported(doc.language))
    }

    // MARK: - Status bar settings

    /// Chooses the font family from the status bar. "System Monospaced" clears the
    /// explicit family so the editor follows the system monospaced font.
    private func applyEditorFontFamily(index: Int, family: String) {
        if index == 0 || family == "System Monospaced" {
            Prefs.fontName = ""
        } else {
            let font = NSFontManager.shared.font(withFamily: family, traits: [], weight: 5,
                                                 size: Prefs.fontSize)
            Prefs.fontName = font?.fontName ?? family
        }
    }

    // MARK: - Preferences propagation

    @objc private func preferencesDidChange(_ notification: Notification) {
        Theme.applyAppearance()
        let languageChanged = appliedLanguage != Prefs.language
        if languageChanged { appliedLanguage = Prefs.language }
        for editor in editors {
            editor.applyPreferences()
        }
        if languageChanged {
            applyInterfaceLanguage()
        }
        tabBar.needsDisplay = true
        findBar.needsDisplay = true
        window?.contentView?.needsDisplay = true
        refreshStatus()
    }

    /// Applies the selected interface language to every piece of the main window.
    private func applyInterfaceLanguage() {
        MenuManager.shared?.install()
        statusBar.applyLocalization()
        findBar.applyLocalization()
        for editor in editors {
            editor.applyLocalization()
        }
        if findBarVisible {
            if findBar.query.isEmpty {
                findBar.setStatus("")
            } else {
                refreshFindHighlights()
            }
        }
        refreshAll()
    }

    // MARK: - Find bar

    private func setFindBarVisible(_ visible: Bool, replace: Bool) {
        guard visible != findBarVisible else {
            if replace { findBar.focusReplaceField() } else { findBar.focusSearchField() }
            return
        }
        findBarVisible = visible
        findBar.isHidden = !visible
        if visible {
            containerBottomToStatus.isActive = false
            containerBottomToFindBar.isActive = true
            if let editor = activeEditor, !editor.document.isHexMode, findBar.query.isEmpty {
                let selection = editor.textView.selectedRange()
                if selection.length > 0, selection.length < 200 {
                    let text = (editor.textView.string as NSString).substring(with: selection)
                    if text.isSingleLine {
                        findBar.setQuery(text)
                    }
                }
            }
            findBar.setStatus("")
        } else {
            containerBottomToFindBar.isActive = false
            containerBottomToStatus.isActive = true
            activeEditor?.clearFindHighlights()
            window?.makeFirstResponder(activeEditor?.textView)
        }
        window?.contentView?.layoutSubtreeIfNeeded()
        if visible {
            if replace { findBar.focusReplaceField() } else { findBar.focusSearchField() }
            refreshFindHighlights()
        }
    }

    @objc func showFind(_ sender: Any?) {
        guard let editor = activeEditor else { return }
        if editor.document.isHexMode { editor.focusHexFind(); return }
        setFindBarVisible(true, replace: false)
    }

    @objc func showReplace(_ sender: Any?) {
        guard let editor = activeEditor else { return }
        if editor.document.isHexMode { editor.focusHexFind(); return }
        setFindBarVisible(true, replace: true)
    }

    private func findSearchRange(for editor: EditorViewController, options: SearchOptions) -> NSRange? {
        if options.inSelection {
            let selection = editor.textView.selectedRange()
            if selection.length > 0 { return selection }
        }
        return nil
    }

    private func matches(for editor: EditorViewController, query: String, options: SearchOptions) -> [NSRange] {
        SearchEngine.findAll(in: editor.textView.string, query: query, options: options,
                             range: findSearchRange(for: editor, options: options))
    }

    func refreshFindHighlights() {
        guard findBarVisible, let editor = activeEditor, !editor.document.isHexMode else { return }
        let query = findBar.query
        guard !query.isEmpty else {
            editor.clearFindHighlights()
            findBar.setStatus("")
            return
        }
        let options = findBar.options
        let all = matches(for: editor, query: query, options: options)
        let selection = editor.textView.selectedRange()
        let current = all.contains(where: { $0 == selection }) ? selection : nil
        editor.applyFindHighlights(ranges: all, current: current)
        findBar.setStatus(all.isEmpty ? L10n.t("No matches")
            : L10n.f(all.count == 1 ? "%d match" : "%d matches", all.count))
    }

    func findBar(_ bar: FindReplaceBar, findNext forward: Bool) {
        guard let editor = activeEditor else { return }
        if editor.document.isHexMode {
            editor.hexToolbarFind(bar.query, asHex: false, forward: forward)
            return
        }
        let query = bar.query
        guard !query.isEmpty else { return }
        let options = bar.options
        let all = matches(for: editor, query: query, options: options)
        guard !all.isEmpty else {
            editor.clearFindHighlights()
            bar.setStatus(L10n.t("No matches"))
            NSSound.beep()
            return
        }
        let selection = editor.textView.selectedRange()
        var target: NSRange?
        if forward {
            target = all.first { $0.location >= selection.upperBound }
            if target == nil, options.wrap {
                target = all.first { $0 != selection } ?? all.first
            }
        } else {
            target = all.last { $0.upperBound <= selection.location }
            if target == nil, options.wrap {
                target = all.last { $0 != selection } ?? all.last
            }
        }
        guard let found = target else {
            bar.setStatus(L10n.t("No more matches"))
            NSSound.beep()
            return
        }
        editor.textView.setSelectedRange(found)
        editor.textView.showFindIndicator(for: found)
        editor.textView.scrollRangeToVisible(found)
        editor.applyFindHighlights(ranges: all, current: found)
        if let index = all.firstIndex(of: found) {
            bar.setStatus(L10n.f("%d of %d", index + 1, all.count))
        }
    }

    func findBarReplaceOne(_ bar: FindReplaceBar) {
        guard let editor = activeEditor, !editor.document.isHexMode else { return }
        let query = bar.query
        guard !query.isEmpty else { return }
        let options = bar.options
        let text = editor.textView.string
        let selection = editor.textView.selectedRange()
        let all = matches(for: editor, query: query, options: options)
        guard !all.isEmpty else {
            editor.clearFindHighlights()
            bar.setStatus(L10n.t("No matches"))
            NSSound.beep()
            return
        }
        // Replace the current match if the selection is on one; otherwise the next match
        // after the caret (wrapping around when enabled).
        var target: NSRange?
        if selection.length > 0, all.contains(where: { $0 == selection }) {
            target = selection
        } else {
            target = all.first { $0.location >= selection.upperBound || $0.location == selection.location }
            if target == nil, options.wrap { target = all.first }
        }
        guard let found = target else {
            bar.setStatus(L10n.t("No more matches"))
            NSSound.beep()
            return
        }
        let replacement = SearchEngine.expandReplacement(in: text, range: found, query: query,
                                                         replacement: bar.replacement, options: options)
        editor.replaceRanges([(found, replacement)])
        let newLength = (replacement as NSString).length
        let caret = NSRange(location: found.location + newLength, length: 0)
        editor.textView.setSelectedRange(caret)
        // Refresh highlights and jump to the next remaining match, if any.
        let updated = SearchEngine.findAll(in: editor.textView.string, query: query, options: options,
                                           range: findSearchRange(for: editor, options: options))
        var next = updated.first { $0.location >= caret.location }
        if next == nil, options.wrap { next = updated.first }
        if let next {
            editor.textView.setSelectedRange(next)
            editor.textView.showFindIndicator(for: next)
            editor.textView.scrollRangeToVisible(next)
            editor.applyFindHighlights(ranges: updated, current: next)
            bar.setStatus(L10n.f("Replaced 1 — %d remaining", updated.count))
        } else {
            editor.applyFindHighlights(ranges: updated, current: nil)
            bar.setStatus(L10n.t("Replaced 1 — no more matches"))
        }
    }

    func findBarReplaceAll(_ bar: FindReplaceBar) {
        guard let editor = activeEditor, !editor.document.isHexMode else { return }
        let query = bar.query
        guard !query.isEmpty else { return }
        let options = bar.options
        let ns = editor.textView.string as NSString
        let full = NSRange(location: 0, length: ns.length)
        var block = full
        if let restricted = findSearchRange(for: editor, options: options) { block = restricted }
        let all = SearchEngine.findAll(in: editor.textView.string, query: query, options: options, range: block)
        guard !all.isEmpty else {
            bar.setStatus(L10n.t("No matches"))
            NSSound.beep()
            return
        }
        if options.regex {
            guard let regex = SearchEngine.regex(for: query, options: options) else {
                bar.setStatus(L10n.t("Invalid regular expression"))
                NSSound.beep()
                return
            }
            let blockString = ns.substring(with: block)
            let replaced = regex.stringByReplacingMatches(in: blockString, options: [],
                                                          range: NSRange(location: 0, length: (blockString as NSString).length),
                                                          withTemplate: bar.replacement)
            editor.replaceRanges([(block, replaced)])
        } else {
            editor.replaceRanges(all.map { ($0, bar.replacement) })
        }
        editor.clearFindHighlights()
        bar.setStatus(L10n.f(all.count == 1 ? "Replaced %d occurrence" : "Replaced %d occurrences", all.count))
    }

    func findBarOptionsChanged(_ bar: FindReplaceBar) {
        refreshFindHighlights()
    }

    func findBarDidClose(_ bar: FindReplaceBar) {
        setFindBarVisible(false, replace: false)
    }

    @objc func findNextAction(_ sender: Any?) {
        guard let editor = activeEditor else { return }
        if editor.document.isHexMode {
            let query = editor.hexToolbar.findField.stringValue
            if query.isEmpty { editor.focusHexFind() } else if !editor.hexView.find(query, asHex: editor.hexToolbar.searchAsHex, forward: true) { NSSound.beep() }
            return
        }
        if !findBarVisible || findBar.query.isEmpty {
            showFind(nil)
        } else {
            findBar(findBar, findNext: true)
        }
    }

    @objc func findPreviousAction(_ sender: Any?) {
        guard let editor = activeEditor else { return }
        if editor.document.isHexMode {
            let query = editor.hexToolbar.findField.stringValue
            if query.isEmpty { editor.focusHexFind() } else if !editor.hexView.find(query, asHex: editor.hexToolbar.searchAsHex, forward: false) { NSSound.beep() }
            return
        }
        if findBarVisible, !findBar.query.isEmpty {
            findBar(findBar, findNext: false)
        } else {
            showFind(nil)
        }
    }

    // MARK: - Session

    func scheduleSessionSave() {
        sessionTimer?.invalidate()
        sessionTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { [weak self] _ in
            self?.saveSessionNow()
        }
    }

    func saveSessionNow() {
        guard Prefs.restoreSession, isWindowLoaded else { return }
        activeEditor?.saveCursorState()
        SessionStore.resetBackups()
        var tabs: [SessionTab] = []
        for editor in editors {
            let doc = editor.document
            var backupFile: String?
            let needsBackup = doc.isDirty || doc.url == nil
            if needsBackup {
                let name = "backup-\(UUID().uuidString).txt"
                let url = SessionStore.backupURL(for: name)
                if doc.isHexMode, let data = doc.hexData {
                    try? data.write(to: url, options: .atomic)
                    backupFile = name
                } else if let data = doc.text.data(using: .utf8) {
                    try? data.write(to: url, options: .atomic)
                    backupFile = name
                }
            }
            tabs.append(SessionTab(path: doc.url?.path,
                                   backupFile: backupFile,
                                   cursorLocation: doc.cursorLocation,
                                   cursorLength: doc.cursorLength,
                                   scrollX: Double(doc.scrollOrigin.x),
                                   scrollY: Double(doc.scrollOrigin.y),
                                   language: doc.language.rawValue,
                                   encodingName: doc.encoding.name,
                                   lineEnding: doc.lineEnding.rawValue,
                                   hexMode: doc.isHexMode,
                                   dirty: doc.isDirty))
        }
        SessionStore.save(tabs: tabs, activeIndex: activeIndex, windowFrame: window?.frame ?? .zero)
    }

    func restoreSession() {
        guard Prefs.restoreSession, let state = SessionStore.load() else {
            addEditor(document: Document())
            return
        }
        if let frameString = state.windowFrame {
            let frame = NSRectFromString(frameString)
            if frame.width >= 400, frame.height >= 300,
               NSScreen.screens.contains(where: { $0.visibleFrame.intersects(frame) }) {
                window?.setFrame(frame, display: false)
            }
        }
        for tab in state.tabs {
            if let doc = restoreDocument(from: tab) {
                addEditor(document: doc, makeActive: false)
            }
        }
        if editors.isEmpty {
            addEditor(document: Document())
            return
        }
        let index = clamp(state.activeIndex, 0, editors.count - 1)
        activateEditor(at: index)
        // Cursor placement (clamped to actual text lengths).
        for editor in editors {
            let length = editor.document.isHexMode ? (editor.document.hexData?.count ?? 0) : editor.textView.textLength
            let location = clamp(editor.document.cursorLocation, 0, length)
            let selLength = clamp(editor.document.cursorLength, 0, length - location)
            editor.document.cursorLocation = location
            editor.document.cursorLength = selLength
            if editor.document.isHexMode {
                editor.hexView.goToOffset(location)
            } else {
                editor.restoreCursorState()
            }
        }
        refreshAll()
    }

    private func restoreDocument(from tab: SessionTab) -> Document? {
        let fm = FileManager.default
        if let backup = tab.backupFile {
            let backupURL = SessionStore.backupURL(for: backup)
            guard let data = try? Data(contentsOf: backupURL) else { return nil }
            let doc = Document()
            if let path = tab.path { doc.url = URL(fileURLWithPath: path) }
            if let encName = tab.encodingName, let enc = TextEncoding.named(encName) { doc.encoding = enc }
            if let raw = tab.lineEnding, let le = LineEnding(rawValue: raw) { doc.lineEnding = le }
            if let lang = Language(rawValue: tab.language), lang != .plainText {
                doc.language = lang
            } else if let url = doc.url {
                doc.language = Language.detect(fileName: url.lastPathComponent)
            }
            if tab.hexMode {
                doc.originalData = doc.url.flatMap { try? Data(contentsOf: $0) }
                doc.isHexMode = true
                doc.hexDataDidChange(data)
            } else {
                let text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
                doc.text = text.normalizingLineEndings()
                doc.isDirty = tab.dirty
            }
            doc.cursorLocation = tab.cursorLocation
            doc.cursorLength = tab.cursorLength
            doc.scrollOrigin = NSPoint(x: tab.scrollX, y: tab.scrollY)
            return doc
        }
        guard let path = tab.path else { return nil }
        let url = URL(fileURLWithPath: path)
        guard fm.fileExists(atPath: path), let doc = try? Document.load(url: url) else { return nil }
        if let lang = Language(rawValue: tab.language), lang != .plainText {
            doc.language = lang
        }
        if tab.hexMode { doc.enterHexMode() }
        doc.cursorLocation = tab.cursorLocation
        doc.cursorLength = tab.cursorLength
        doc.scrollOrigin = NSPoint(x: tab.scrollX, y: tab.scrollY)
        return doc
    }
}
