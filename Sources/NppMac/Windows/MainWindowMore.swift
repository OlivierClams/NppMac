import AppKit

extension MainWindowController {

    // MARK: - File actions

    @objc func newDocumentAction(_ sender: Any?) {
        newDocument()
    }

    @objc func openDocumentAction(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.message = L10n.t("Choose one or more files to open")
        panel.prompt = L10n.t("Open")
        guard panel.runModal() == .OK else { return }
        open(urls: panel.urls)
    }

    @objc func openRecentAction(_ sender: NSMenuItem) {
        guard let path = sender.representedObject as? String else { return }
        open(urls: [URL(fileURLWithPath: path)])
    }

    @objc func saveDocumentAction(_ sender: Any?) {
        guard let doc = activeDocument else { return }
        saveDocument(doc)
    }

    @objc func saveDocumentAsAction(_ sender: Any?) {
        guard let doc = activeDocument else { return }
        saveDocumentAs(doc)
    }

    @objc func saveACopyAction(_ sender: Any?) {
        guard let doc = activeDocument else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = doc.displayName
        panel.canCreateDirectories = true
        panel.message = L10n.t("Save a copy of the document")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data: Data
            if doc.isHexMode, let hex = doc.hexData {
                data = hex
            } else {
                data = try doc.encodedData()
            }
            try data.write(to: url, options: .atomic)
            Prefs.addRecentFile(url)
            MenuManager.shared?.refreshRecent()
        } catch {
            showError(L10n.t("Could not save a copy."), informative: error.localizedDescription)
        }
    }

    @objc func saveAllDocumentsAction(_ sender: Any?) {
        for doc in editors.map({ $0.document }) where doc.isDirty {
            if !saveDocument(doc) { break }
        }
    }

    @objc func reloadDocumentAction(_ sender: Any?) {
        guard let editor = activeEditor else { return }
        let doc = editor.document
        guard doc.url != nil else { NSSound.beep(); return }
        if doc.isDirty {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = L10n.f("Reload “%@”?", doc.displayName)
            alert.informativeText = L10n.t("Your unsaved changes will be lost.")
            alert.addButton(withTitle: L10n.t("Reload"))
            alert.addButton(withTitle: L10n.t("Cancel"))
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        if doc.isHexMode { editor.setHexMode(false) }
        do {
            try doc.reload()
            editor.reloadTextFromDocument()
            refreshAll()
            scheduleSessionSave()
        } catch {
            showError(L10n.f("Could not reload “%@”.", doc.displayName), informative: error.localizedDescription)
        }
    }

    @objc func printDocumentAction(_ sender: Any?) {
        guard let editor = activeEditor, !editor.document.isHexMode else { NSSound.beep(); return }
        let textView = editor.textView!
        let operation = NSPrintOperation(view: textView)
        operation.showsPrintPanel = true
        operation.showsProgressPanel = true
        operation.run()
    }

    // MARK: - Edit actions

    @objc func undoAction(_ sender: Any?) {
        guard let doc = activeDocument, doc.undoManager.canUndo else { return }
        doc.undoManager.undo()
        activeEditor?.textView.needsDisplay = true
        activeEditor?.hexView.needsDisplay = true
        refreshAll()
    }

    @objc func redoAction(_ sender: Any?) {
        guard let doc = activeDocument, doc.undoManager.canRedo else { return }
        doc.undoManager.redo()
        activeEditor?.textView.needsDisplay = true
        activeEditor?.hexView.needsDisplay = true
        refreshAll()
    }

    @objc func duplicateLineAction(_ sender: Any?) { activeEditor?.duplicateLine() }
    @objc func deleteLineAction(_ sender: Any?) { activeEditor?.deleteLine() }
    @objc func moveLineUpAction(_ sender: Any?) { activeEditor?.moveLine(up: true) }
    @objc func moveLineDownAction(_ sender: Any?) { activeEditor?.moveLine(up: false) }
    @objc func toggleCommentAction(_ sender: Any?) { activeEditor?.toggleComment() }
    @objc func formatSourceCodeAction(_ sender: Any?) { activeEditor?.formatSourceCode() }
    @objc func indentAction(_ sender: Any?) { activeEditor?.shiftIndent(outdent: false) }
    @objc func outdentAction(_ sender: Any?) { activeEditor?.shiftIndent(outdent: true) }

    @objc func uppercaseAction(_ sender: Any?) {
        activeEditor?.transformCase { $0.uppercased() }
    }

    @objc func lowercaseAction(_ sender: Any?) {
        activeEditor?.transformCase { $0.lowercased() }
    }

    @objc func invertCaseAction(_ sender: Any?) {
        activeEditor?.transformCase { text in
            String(text.map { ch -> Character in
                if ch.isUppercase { return String(ch).lowercased().first ?? ch }
                if ch.isLowercase { return String(ch).uppercased().first ?? ch }
                return ch
            })
        }
    }

    @objc func sortLinesAscendingAction(_ sender: Any?) { activeEditor?.sortLines(ascending: true) }
    @objc func sortLinesDescendingAction(_ sender: Any?) { activeEditor?.sortLines(ascending: false) }
    @objc func trimTrailingWhitespaceAction(_ sender: Any?) { activeEditor?.trimTrailingWhitespace() }
    @objc func joinLinesAction(_ sender: Any?) { activeEditor?.joinLines() }

    @objc func completeWordAction(_ sender: Any?) {
        guard let editor = activeEditor, !editor.document.isHexMode else { return }
        window?.makeFirstResponder(editor.textView)
        editor.textView.complete(nil)
    }

    @objc func copyFullPathAction(_ sender: Any?) {
        guard let url = activeDocument?.url else { NSSound.beep(); return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.path, forType: .string)
    }

    @objc func copyFileNameAction(_ sender: Any?) {
        guard let doc = activeDocument else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(doc.url?.lastPathComponent ?? doc.displayName, forType: .string)
    }

    // MARK: - View actions

    @objc func zoomInAction(_ sender: Any?) { Prefs.fontSize = min(72, Prefs.fontSize + 1) }
    @objc func zoomOutAction(_ sender: Any?) { Prefs.fontSize = max(7, Prefs.fontSize - 1) }
    @objc func resetZoomAction(_ sender: Any?) { Prefs.fontSize = 13 }
    @objc func toggleWordWrapAction(_ sender: Any?) { Prefs.wordWrap.toggle() }
    @objc func toggleLineNumbersAction(_ sender: Any?) { Prefs.showLineNumbers.toggle() }
    @objc func toggleInvisiblesAction(_ sender: Any?) { Prefs.showInvisibles.toggle() }
    @objc func toggleEOLAction(_ sender: Any?) { Prefs.showEOL.toggle() }
    @objc func toggleHighlightCurrentLineAction(_ sender: Any?) { Prefs.highlightCurrentLine.toggle() }
    @objc func toggleHexViewAction(_ sender: Any?) { activeEditor?.toggleHexMode() }
    @objc func toggleFullScreenAction(_ sender: Any?) { window?.toggleFullScreen(sender) }

    @objc func toggleAlwaysOnTopAction(_ sender: Any?) {
        guard let window else { return }
        window.level = window.level == .floating ? .normal : .floating
    }

    @objc func setThemeAction(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String else { return }
        Prefs.themeMode = raw
    }

    // MARK: - Encoding & language

    @objc func setEncodingAction(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String else { return }
        applyDocumentEncoding(named: name)
    }

    /// Shared by the Encoding menu and the status bar encoding selector.
    func applyDocumentEncoding(named name: String) {
        guard let encoding = TextEncoding.named(name), let doc = activeDocument else { return }
        guard doc.encoding != encoding else { return }
        doc.encoding = encoding
        doc.isDirty = true
        refreshAll()
        scheduleSessionSave()
    }

    @objc func reloadWithEncodingAction(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String, let encoding = TextEncoding.named(name),
              let editor = activeEditor else { return }
        let doc = editor.document
        guard doc.url != nil else { NSSound.beep(); return }
        if doc.isDirty {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = L10n.f("Reload “%@”?", doc.displayName)
            alert.informativeText = L10n.t("The document will be reloaded from disk and unsaved changes will be lost.")
            alert.addButton(withTitle: L10n.t("Reload"))
            alert.addButton(withTitle: L10n.t("Cancel"))
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        if doc.isHexMode { editor.setHexMode(false) }
        do {
            try doc.reload(with: encoding)
            editor.reloadTextFromDocument()
            refreshAll()
            scheduleSessionSave()
        } catch {
            showError(L10n.f("Could not reload with %@.", encoding.name), informative: error.localizedDescription)
        }
    }

    @objc func changeLineEndingAction(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let ending = LineEnding(rawValue: raw),
              let doc = activeDocument else { return }
        guard doc.lineEnding != ending else { return }
        doc.lineEnding = ending
        doc.isDirty = true
        refreshAll()
        scheduleSessionSave()
    }

    @objc func selectLanguageAction(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let language = Language(rawValue: raw),
              let editor = activeEditor else { return }
        editor.document.language = language
        editor.highlightNow()
        refreshAll()
        scheduleSessionSave()
    }

    // MARK: - Macros

    @objc func toggleMacroRecordingAction(_ sender: Any?) {
        if MacroManager.shared.isRecording {
            lastMacro = MacroManager.shared.stopRecording()
            refreshAll()
        } else {
            guard let editor = activeEditor, !editor.document.isHexMode else { NSSound.beep(); return }
            MacroManager.shared.startRecording(for: editor.document)
            refreshAll()
        }
    }

    @objc func playMacroAction(_ sender: Any?) {
        guard !MacroManager.shared.isRecording, let recorder = lastMacro,
              let editor = activeEditor, !editor.document.isHexMode, !recorder.steps.isEmpty else {
            NSSound.beep()
            return
        }
        recorder.play(on: editor)
        refreshAll()
    }

    @objc func saveMacroAction(_ sender: Any?) {
        guard let recorder = lastMacro, !recorder.steps.isEmpty else { NSSound.beep(); return }
        let alert = NSAlert()
        alert.messageText = L10n.t("Save Macro")
        alert.informativeText = L10n.t("Enter a name for this macro:")
        alert.addButton(withTitle: L10n.t("Save"))
        alert.addButton(withTitle: L10n.t("Cancel"))
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.stringValue = "Macro \(MacroManager.shared.savedMacros().count + 1)"
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        if alert.runModal() == .alertFirstButtonReturn {
            let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return }
            do {
                _ = try MacroManager.shared.save(recorder, name: name)
                MenuManager.shared?.refreshMacros()
            } catch {
                showError(L10n.t("Could not save the macro."), informative: error.localizedDescription)
            }
        }
    }

    @objc func runSavedMacroAction(_ sender: NSMenuItem) {
        guard let nsURL = sender.representedObject as? NSURL,
              let editor = activeEditor, !editor.document.isHexMode else { return }
        let url = nsURL as URL
        if MacroManager.shared.isRecording { NSSound.beep(); return }
        do {
            let steps = try MacroManager.shared.loadSteps(from: url)
            let recorder = MacroRecorder(document: editor.document)
            recorder.steps = steps
            recorder.play(on: editor)
            refreshAll()
        } catch {
            showError(L10n.t("Could not load the macro."), informative: error.localizedDescription)
        }
    }

    // MARK: - Navigation & bookmarks

    @objc func goToLineAction(_ sender: Any?) {
        guard let editor = activeEditor else { return }
        if editor.document.isHexMode {
            editor.focusHexOffset()
            return
        }
        let alert = NSAlert()
        alert.messageText = L10n.t("Go to Line")
        alert.informativeText = L10n.f("Line number (1 – %d):", editor.lineStarts.count)
        alert.addButton(withTitle: L10n.t("Go"))
        alert.addButton(withTitle: L10n.t("Cancel"))
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 180, height: 24))
        field.stringValue = String(editor.currentLineIndex + 1)
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        if alert.runModal() == .alertFirstButtonReturn,
           let number = Int(field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)) {
            editor.goToLine(number)
        }
    }

    @objc func matchingBraceAction(_ sender: Any?) {
        activeEditor?.goToMatchingBrace()
    }

    @objc func toggleBookmarkAction(_ sender: Any?) {
        guard let editor = activeEditor, !editor.document.isHexMode else { return }
        let line = editor.currentLineIndex + 1
        if editor.document.bookmarks.contains(line) {
            editor.document.bookmarks.remove(line)
        } else {
            editor.document.bookmarks.insert(line)
        }
        editor.ruler.needsDisplay = true
        scheduleSessionSave()
    }

    @objc func nextBookmarkAction(_ sender: Any?) {
        guard let editor = activeEditor, !editor.document.bookmarks.isEmpty else { NSSound.beep(); return }
        let current = editor.currentLineIndex + 1
        let sorted = editor.document.bookmarks.sorted()
        let target = sorted.first(where: { $0 > current }) ?? sorted[0]
        editor.goToLine(target)
    }

    @objc func previousBookmarkAction(_ sender: Any?) {
        guard let editor = activeEditor, !editor.document.bookmarks.isEmpty else { NSSound.beep(); return }
        let current = editor.currentLineIndex + 1
        let sorted = editor.document.bookmarks.sorted()
        let target = sorted.last(where: { $0 < current }) ?? sorted[sorted.count - 1]
        editor.goToLine(target)
    }

    @objc func clearBookmarksAction(_ sender: Any?) {
        guard let editor = activeEditor else { return }
        editor.document.bookmarks.removeAll()
        editor.ruler.needsDisplay = true
    }

    // MARK: - Tab navigation

    @objc func nextTabAction(_ sender: Any?) {
        guard editors.count > 1 else { return }
        activeEditor?.saveCursorState()
        activateEditor(at: (activeIndex + 1) % editors.count)
    }

    @objc func previousTabAction(_ sender: Any?) {
        guard editors.count > 1 else { return }
        activeEditor?.saveCursorState()
        activateEditor(at: (activeIndex - 1 + editors.count) % editors.count)
    }

    // MARK: - Tools & windows

    @objc func findInFilesAction(_ sender: Any?) {
        if findInFilesController == nil {
            findInFilesController = FindInFilesWindowController(mainWindowController: self)
        }
        findInFilesController?.showWindow(nil)
        findInFilesController?.window?.makeKeyAndOrderFront(nil)
    }

    @objc func showPreferencesAction(_ sender: Any?) {
        if preferencesController == nil {
            preferencesController = PreferencesWindowController()
        }
        preferencesController?.showWindow(nil)
        preferencesController?.window?.makeKeyAndOrderFront(nil)
    }

    @objc func toggleRecordingFromMenu(_ sender: Any?) {
        toggleMacroRecordingAction(sender)
    }

    // MARK: - Validation

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        let action = menuItem.action
        let editor = activeEditor
        let doc = activeDocument
        let textMode = editor != nil && !(doc?.isHexMode ?? false)

        switch action {
        case #selector(undoAction(_:)):
            let name = L10n.undoAction(doc?.undoManager.undoActionName ?? "")
            menuItem.title = name.isEmpty ? L10n.t("Undo") : L10n.f("Undo %@", name)
            return doc?.undoManager.canUndo ?? false
        case #selector(redoAction(_:)):
            let name = L10n.undoAction(doc?.undoManager.redoActionName ?? "")
            menuItem.title = name.isEmpty ? L10n.t("Redo") : L10n.f("Redo %@", name)
            return doc?.undoManager.canRedo ?? false

        case #selector(saveDocumentAction(_:)):
            return doc != nil
        case #selector(saveDocumentAsAction(_:)), #selector(saveACopyAction(_:)), #selector(closeCurrentTab(_:)):
            return doc != nil
        case #selector(reloadDocumentAction(_:)):
            return doc?.url != nil
        case #selector(printDocumentAction(_:)):
            return textMode
        case #selector(closeAllTabs(_:)):
            return !editors.isEmpty

        case #selector(duplicateLineAction(_:)), #selector(deleteLineAction(_:)),
             #selector(moveLineUpAction(_:)), #selector(moveLineDownAction(_:)),
             #selector(toggleCommentAction(_:)), #selector(indentAction(_:)), #selector(outdentAction(_:)),
             #selector(uppercaseAction(_:)), #selector(lowercaseAction(_:)), #selector(invertCaseAction(_:)),
             #selector(sortLinesAscendingAction(_:)), #selector(sortLinesDescendingAction(_:)),
             #selector(trimTrailingWhitespaceAction(_:)), #selector(joinLinesAction(_:)),
             #selector(completeWordAction(_:)), #selector(matchingBraceAction(_:)):
            return textMode
        case #selector(formatSourceCodeAction(_:)):
            return textMode && SourceFormatter.isSupported(doc?.language ?? .plainText)

        case #selector(copyFullPathAction(_:)):
            return doc?.url != nil
        case #selector(copyFileNameAction(_:)):
            return doc != nil

        case #selector(zoomInAction(_:)):
            return Prefs.fontSize < 72
        case #selector(zoomOutAction(_:)):
            return Prefs.fontSize > 7
        case #selector(resetZoomAction(_:)):
            return true
        case #selector(toggleWordWrapAction(_:)):
            menuItem.state = Prefs.wordWrap ? .on : .off
            return true
        case #selector(toggleLineNumbersAction(_:)):
            menuItem.state = Prefs.showLineNumbers ? .on : .off
            return true
        case #selector(toggleInvisiblesAction(_:)):
            menuItem.state = Prefs.showInvisibles ? .on : .off
            return true
        case #selector(toggleEOLAction(_:)):
            menuItem.state = Prefs.showEOL ? .on : .off
            return true
        case #selector(toggleHighlightCurrentLineAction(_:)):
            menuItem.state = Prefs.highlightCurrentLine ? .on : .off
            return true
        case #selector(toggleHexViewAction(_:)):
            menuItem.state = (doc?.isHexMode ?? false) ? .on : .off
            return editor != nil
        case #selector(toggleAlwaysOnTopAction(_:)):
            menuItem.state = window?.level == .floating ? .on : .off
            return true
        case #selector(toggleFullScreenAction(_:)):
            return true

        case #selector(setThemeAction(_:)):
            menuItem.state = (menuItem.representedObject as? String) == Prefs.themeMode ? .on : .off
            return true
        case #selector(selectLanguageAction(_:)):
            menuItem.state = (menuItem.representedObject as? String) == doc?.language.rawValue ? .on : .off
            return editor != nil
        case #selector(setEncodingAction(_:)):
            menuItem.state = (menuItem.representedObject as? String) == doc?.encoding.name ? .on : .off
            return doc != nil
        case #selector(reloadWithEncodingAction(_:)):
            return doc?.url != nil
        case #selector(changeLineEndingAction(_:)):
            menuItem.state = (menuItem.representedObject as? String) == doc?.lineEnding.rawValue ? .on : .off
            return doc != nil

        case #selector(toggleMacroRecordingAction(_:)):
            if MacroManager.shared.isRecording {
                menuItem.title = L10n.t("Stop Recording")
                return true
            }
            menuItem.title = L10n.t("Start Recording")
            return textMode
        case #selector(playMacroAction(_:)):
            return lastMacro != nil && !(lastMacro?.steps.isEmpty ?? true) && !MacroManager.shared.isRecording && textMode
        case #selector(saveMacroAction(_:)):
            return lastMacro != nil && !(lastMacro?.steps.isEmpty ?? true)

        case #selector(goToLineAction(_:)), #selector(findInFilesAction(_:)):
            return editor != nil
        case #selector(toggleBookmarkAction(_:)):
            return textMode
        case #selector(nextBookmarkAction(_:)), #selector(previousBookmarkAction(_:)):
            return textMode && !(doc?.bookmarks.isEmpty ?? true)
        case #selector(clearBookmarksAction(_:)):
            return textMode && !(doc?.bookmarks.isEmpty ?? true)
        case #selector(findNextAction(_:)), #selector(findPreviousAction(_:)):
            return editor != nil
        case #selector(showFind(_:)), #selector(showReplace(_:)):
            return editor != nil

        default:
            return true
        }
    }
}
