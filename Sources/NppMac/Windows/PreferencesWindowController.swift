import AppKit

final class PreferencesWindowController: NSWindowController {

    private let fontPopup = NSPopUpButton()
    private let sizeField = NSTextField()
    private let sizeStepper = NSStepper()
    private let tabWidthPopup = NSPopUpButton()
    private let spacesCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let autoIndentCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let wordWrapCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let lineNumbersCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let currentLineCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let invisiblesCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let eolCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let themePopup = NSPopUpButton()
    let languagePopup = NSPopUpButton()
    private let encodingPopup = NSPopUpButton()
    private let lineEndingPopup = NSPopUpButton()
    private let restoreSessionCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let localization = LocalizationBag()
    private var appliedLanguage = Prefs.language

    init() {
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 640),
                           styleMask: [.titled, .closable],
                           backing: .buffered, defer: false)
        win.title = L10n.t("Preferences")
        win.isReleasedWhenClosed = false
        super.init(window: win)
        setupUI()
        syncUI()
        NotificationCenter.default.addObserver(self, selector: #selector(prefsChanged(_:)),
                                               name: Prefs.didChangeNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    /// Re-applies localized titles and labels without rebuilding the controls, so the
    /// language popup can switch the whole interface immediately from its own action.
    func applyLanguage() {
        window?.title = L10n.t("Preferences")
        localization.refresh()
    }

    /// ⌘W closes this window when it is the key window.
    @objc func closeCurrentTab(_ sender: Any?) {
        window?.performClose(sender)
    }

    // MARK: - UI

    private func label(_ key: String) -> NSTextField {
        let field = NSTextField(labelWithString: "")
        field.alignment = .right
        localization.add { [weak field] in field?.stringValue = L10n.t(key) }
        return field
    }

    private func spacer() -> NSView { NSView() }

    private func section(_ key: String, rows: [[NSView]]) -> NSView {
        let header = NSTextField(labelWithString: "")
        header.font = .boldSystemFont(ofSize: 13)
        localization.add { [weak header] in header?.stringValue = L10n.t(key) }
        let grid = NSGridView(views: rows)
        grid.rowSpacing = 8
        grid.columnSpacing = 10
        grid.column(at: 0).xPlacement = .trailing
        grid.xPlacement = .leading
        let stack = NSStackView(views: [header, grid])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        return stack
    }

    private func setupUI() {
        guard let content = window?.contentView else { return }

        fontPopup.target = self
        fontPopup.action = #selector(fontFamilyChanged(_:))
        fontPopup.addItems(withTitles: Prefs.monospacedFamilies().enumerated().map {
            $0.offset == 0 ? L10n.t("System Monospaced") : $0.element
        })
        fontPopup.widthAnchor.constraint(greaterThanOrEqualToConstant: 200).isActive = true
        localization.add { [weak fontPopup] in
            fontPopup?.item(at: 0)?.title = L10n.t("System Monospaced")
        }

        sizeField.target = self
        sizeField.action = #selector(fontSizeFieldChanged(_:))
        sizeField.alignment = .right
        sizeField.widthAnchor.constraint(equalToConstant: 48).isActive = true
        sizeStepper.minValue = 7
        sizeStepper.maxValue = 72
        sizeStepper.increment = 1
        sizeStepper.target = self
        sizeStepper.action = #selector(fontSizeStepperChanged(_:))
        let sizeRow = NSStackView(views: [sizeField, sizeStepper])
        sizeRow.orientation = .horizontal
        sizeRow.spacing = 4

        tabWidthPopup.target = self
        tabWidthPopup.action = #selector(tabWidthChanged(_:))
        for width in 1...12 {
            let unit = width == 1 ? "%d column" : "%d columns"
            tabWidthPopup.addItem(withTitle: L10n.f(unit, width))
            tabWidthPopup.lastItem?.tag = width
        }
        localization.add { [weak tabWidthPopup] in
            for width in 1...12 {
                let unit = width == 1 ? "%d column" : "%d columns"
                tabWidthPopup?.itemArray.first { $0.tag == width }?.title = L10n.f(unit, width)
            }
        }

        let checkboxTitles: [(NSButton, String, Selector)] = [
            (spacesCheck, "Insert spaces instead of tabs", #selector(spacesChanged(_:))),
            (autoIndentCheck, "Auto-indent on new line", #selector(autoIndentChanged(_:))),
            (wordWrapCheck, "Word wrap", #selector(wordWrapChanged(_:))),
            (lineNumbersCheck, "Show line numbers", #selector(lineNumbersChanged(_:))),
            (currentLineCheck, "Highlight current line", #selector(currentLineChanged(_:))),
            (invisiblesCheck, "Show space and tab characters", #selector(invisiblesChanged(_:))),
            (eolCheck, "Show end-of-line characters", #selector(eolChanged(_:))),
            (restoreSessionCheck, "Remember open tabs and unsaved documents", #selector(restoreSessionChanged(_:)))
        ]
        for (check, title, action) in checkboxTitles {
            localization.add { [weak check] in check?.title = L10n.t(title) }
            check.target = self
            check.action = action
        }

        themePopup.target = self
        themePopup.action = #selector(themeChanged(_:))
        for mode in ThemeMode.allCases {
            themePopup.addItem(withTitle: mode.title)
            themePopup.lastItem?.representedObject = mode.rawValue
        }
        localization.add { [weak themePopup] in
            for (index, mode) in ThemeMode.allCases.enumerated() {
                themePopup?.item(at: index)?.title = mode.title
            }
        }

        languagePopup.target = self
        languagePopup.action = #selector(languageChanged(_:))
        for language in AppLanguage.allCases {
            languagePopup.addItem(withTitle: language.title)
            languagePopup.lastItem?.representedObject = language.rawValue
        }

        encodingPopup.target = self
        encodingPopup.action = #selector(defaultEncodingChanged(_:))
        for encoding in TextEncoding.all {
            encodingPopup.addItem(withTitle: encoding.name)
            encodingPopup.lastItem?.representedObject = encoding.name
        }

        lineEndingPopup.target = self
        lineEndingPopup.action = #selector(defaultLineEndingChanged(_:))
        for ending in LineEnding.allCases {
            lineEndingPopup.addItem(withTitle: ending.longName)
            lineEndingPopup.lastItem?.representedObject = ending.rawValue
        }

        let editorSection = section("Editor", rows: [
            [label("Font:"), fontPopup],
            [label("Font size:"), sizeRow],
            [label("Tab width:"), tabWidthPopup],
            [spacer(), spacesCheck],
            [spacer(), autoIndentCheck],
            [spacer(), wordWrapCheck],
            [spacer(), lineNumbersCheck],
            [spacer(), currentLineCheck],
            [spacer(), invisiblesCheck],
            [spacer(), eolCheck]
        ])

        let appearanceSection = section("Appearance", rows: [
            [label("Language:"), languagePopup],
            [label("Theme:"), themePopup]
        ])

        let filesSection = section("New Documents & Session", rows: [
            [label("Default encoding:"), encodingPopup],
            [label("Default line ending:"), lineEndingPopup],
            [spacer(), restoreSessionCheck]
        ])

        let resetButton = NSButton(title: L10n.t("Restore Defaults"), target: self, action: #selector(resetDefaults(_:)))
        resetButton.bezelStyle = .rounded
        localization.add { [weak resetButton] in resetButton?.title = L10n.t("Restore Defaults") }

        let root = NSStackView(views: [editorSection, appearanceSection, filesSection, resetButton])
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 18
        root.edgeInsets = NSEdgeInsets(top: 20, left: 24, bottom: 20, right: 24)
        root.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(root)
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            root.topAnchor.constraint(equalTo: content.topAnchor)
        ])
    }

    // MARK: - Sync

    func syncUI() {
        let families = Prefs.monospacedFamilies()
        if Prefs.fontName.isEmpty {
            fontPopup.selectItem(at: 0)
        } else {
            let family = Prefs.editorFont.familyName ?? ""
            if let index = families.firstIndex(of: family) {
                fontPopup.selectItem(at: index)
            } else {
                fontPopup.selectItem(at: 0)
            }
        }
        sizeField.integerValue = Int(round(Prefs.fontSize))
        sizeStepper.integerValue = Int(round(Prefs.fontSize))
        let width = clamp(Prefs.tabWidth, 1, 12)
        tabWidthPopup.selectItem(withTag: width)
        spacesCheck.state = Prefs.useSpaces ? .on : .off
        autoIndentCheck.state = Prefs.autoIndent ? .on : .off
        wordWrapCheck.state = Prefs.wordWrap ? .on : .off
        lineNumbersCheck.state = Prefs.showLineNumbers ? .on : .off
        currentLineCheck.state = Prefs.highlightCurrentLine ? .on : .off
        invisiblesCheck.state = Prefs.showInvisibles ? .on : .off
        eolCheck.state = Prefs.showEOL ? .on : .off
        languagePopup.selectItem(at: AppLanguage.allCases.firstIndex(of: Prefs.appLanguage) ?? 0)
        themePopup.selectItem(at: ThemeMode.allCases.firstIndex(where: { $0.rawValue == Prefs.themeMode }) ?? 0)
        encodingPopup.selectItem(withTitle: Prefs.defaultEncodingName)
        lineEndingPopup.selectItem(at: LineEnding.allCases.firstIndex(of: Prefs.defaultLineEnding) ?? 0)
        restoreSessionCheck.state = Prefs.restoreSession ? .on : .off
    }

    @objc private func prefsChanged(_ notification: Notification) {
        if appliedLanguage != Prefs.language {
            appliedLanguage = Prefs.language
            applyLanguage()
        }
        syncUI()
    }

    // MARK: - Actions

    @objc private func fontFamilyChanged(_ sender: NSPopUpButton) {
        let title = sender.titleOfSelectedItem ?? ""
        if sender.indexOfSelectedItem == 0 {
            Prefs.fontName = ""
        } else {
            let font = NSFontManager.shared.font(withFamily: title, traits: [], weight: 5, size: Prefs.fontSize)
            Prefs.fontName = font?.fontName ?? title
        }
    }

    @objc private func fontSizeFieldChanged(_ sender: NSTextField) {
        let value = clamp(sender.integerValue, 7, 72)
        Prefs.fontSize = CGFloat(value)
        sizeField.integerValue = value
        sizeStepper.integerValue = value
    }

    @objc private func fontSizeStepperChanged(_ sender: NSStepper) {
        let value = clamp(sender.integerValue, 7, 72)
        Prefs.fontSize = CGFloat(value)
        sizeField.integerValue = value
    }

    @objc private func tabWidthChanged(_ sender: NSPopUpButton) {
        Prefs.tabWidth = clamp(sender.selectedTag(), 1, 12)
    }

    @objc private func spacesChanged(_ sender: NSButton) { Prefs.useSpaces = sender.state == .on }
    @objc private func autoIndentChanged(_ sender: NSButton) { Prefs.autoIndent = sender.state == .on }
    @objc private func wordWrapChanged(_ sender: NSButton) { Prefs.wordWrap = sender.state == .on }
    @objc private func lineNumbersChanged(_ sender: NSButton) { Prefs.showLineNumbers = sender.state == .on }
    @objc private func currentLineChanged(_ sender: NSButton) { Prefs.highlightCurrentLine = sender.state == .on }
    @objc private func invisiblesChanged(_ sender: NSButton) { Prefs.showInvisibles = sender.state == .on }
    @objc private func eolChanged(_ sender: NSButton) { Prefs.showEOL = sender.state == .on }
    @objc private func restoreSessionChanged(_ sender: NSButton) { Prefs.restoreSession = sender.state == .on }

    @objc private func languageChanged(_ sender: NSPopUpButton) {
        guard let raw = sender.selectedItem?.representedObject as? String,
              AppLanguage(rawValue: raw) != nil,
              Prefs.language != raw else { return }
        Prefs.language = raw
    }

    @objc private func themeChanged(_ sender: NSPopUpButton) {
        guard let raw = sender.selectedItem?.representedObject as? String else { return }
        Prefs.themeMode = raw
    }

    @objc private func defaultEncodingChanged(_ sender: NSPopUpButton) {
        guard let name = sender.selectedItem?.representedObject as? String else { return }
        Prefs.defaultEncodingName = name
    }

    @objc private func defaultLineEndingChanged(_ sender: NSPopUpButton) {
        guard let raw = sender.selectedItem?.representedObject as? String else { return }
        Prefs.defaultLineEnding = LineEnding(rawValue: raw) ?? .lf
    }

    @objc private func resetDefaults(_ sender: Any?) {
        Prefs.fontName = ""
        Prefs.fontSize = 13
        Prefs.tabWidth = 4
        Prefs.useSpaces = true
        Prefs.autoIndent = true
        Prefs.wordWrap = false
        Prefs.showLineNumbers = true
        Prefs.highlightCurrentLine = true
        Prefs.showInvisibles = false
        Prefs.showEOL = false
        Prefs.themeMode = ThemeMode.system.rawValue
        Prefs.defaultEncodingName = TextEncoding.utf8.name
        Prefs.defaultLineEnding = .lf
        Prefs.restoreSession = true
        Prefs.language = AppLanguage.english.rawValue
        syncUI()
    }
}
