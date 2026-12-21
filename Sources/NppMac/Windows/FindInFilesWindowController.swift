import AppKit

final class FindInFilesWindowController: NSWindowController, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {

    struct Hit {
        let url: URL
        let line: Int
        let column: Int
        let matchLength: Int
        let lineText: String
    }

    private weak var mainWindowController: MainWindowController?

    let searchField = NSSearchField()
    let directoryField = NSTextField()
    private let caseCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let wholeWordCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let regexCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let subfoldersCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    let searchButton = NSButton(title: "", target: nil, action: nil)
    let statusLabel = NSTextField(labelWithString: "")
    private let spinner = NSProgressIndicator()
    let tableView = NSTableView()
    private let scrollView = NSScrollView()
    private let localization = LocalizationBag()
    private var appliedLanguage = Prefs.language

    private var hits: [Hit] = []
    private var searchToken = UUID()

    /// Status bar state is kept semantically so it can be re-rendered in the new
    /// language without repeating the search.
    private enum StatusState {
        case idle
        case searching
        case directoryNotFound
        case invalidRegex
        case results(Outcome)
    }
    private var statusState: StatusState = .idle

    init(mainWindowController: MainWindowController) {
        self.mainWindowController = mainWindowController
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 880, height: 560),
                           styleMask: [.titled, .closable, .miniaturizable, .resizable],
                           backing: .buffered, defer: false)
        win.title = L10n.t("Find in Files")
        win.minSize = NSSize(width: 640, height: 360)
        win.isReleasedWhenClosed = false
        win.setFrameAutosaveName("NppMacFindInFilesWindow")
        super.init(window: win)
        setupUI()
        NotificationCenter.default.addObserver(self, selector: #selector(preferencesDidChange(_:)),
                                               name: Prefs.didChangeNotification, object: nil)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func preferencesDidChange(_ notification: Notification) {
        guard appliedLanguage != Prefs.language else { return }
        appliedLanguage = Prefs.language
        applyLanguage()
    }

    /// Re-applies localized window title, labels, columns and status text in place.
    func applyLanguage() {
        window?.title = L10n.t("Find in Files")
        localization.refresh()
        refreshStatusLabel()
    }

    /// ⌘W closes this window when it is the key window.
    @objc func closeCurrentTab(_ sender: Any?) {
        window?.performClose(sender)
    }

    private func setupUI() {
        guard let content = window?.contentView else { return }

        let findLabel = NSTextField(labelWithString: "")
        findLabel.alignment = .right
        findLabel.widthAnchor.constraint(equalToConstant: 64).isActive = true
        localization.add { [weak findLabel] in findLabel?.stringValue = L10n.t("Find:") }
        searchField.placeholderString = L10n.t("Text or regular expression")
        searchField.delegate = self
        searchField.target = self
        searchField.action = #selector(startSearch(_:))
        searchField.sendsWholeSearchString = true
        localization.add { [weak searchField] in searchField?.placeholderString = L10n.t("Text or regular expression") }

        searchButton.title = L10n.t("Find All")
        localization.add { [weak searchButton] in searchButton?.title = L10n.t("Find All") }
        searchButton.target = self
        searchButton.action = #selector(startSearch(_:))
        searchButton.bezelStyle = .rounded
        searchButton.keyEquivalent = "\r"

        let dirLabel = NSTextField(labelWithString: "")
        dirLabel.alignment = .right
        dirLabel.widthAnchor.constraint(equalToConstant: 64).isActive = true
        localization.add { [weak dirLabel] in dirLabel?.stringValue = L10n.t("Directory:") }
        directoryField.placeholderString = L10n.t("Folder to search")
        localization.add { [weak directoryField] in directoryField?.placeholderString = L10n.t("Folder to search") }
        let browseButton = NSButton(title: L10n.t("Browse…"), target: self, action: #selector(browseDirectory(_:)))
        browseButton.bezelStyle = .rounded
        localization.add { [weak browseButton] in browseButton?.title = L10n.t("Browse…") }

        let checkboxTitles: [(NSButton, String)] = [
            (caseCheck, "Match case"),
            (wholeWordCheck, "Whole word"),
            (regexCheck, "Regex"),
            (subfoldersCheck, "In all subfolders")
        ]
        for (check, title) in checkboxTitles {
            localization.add { [weak check] in check?.title = L10n.t(title) }
            check.controlSize = .small
            check.font = .systemFont(ofSize: 11)
        }
        subfoldersCheck.state = .on

        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row1 = NSStackView(views: [findLabel, searchField, searchButton])
        row1.orientation = .horizontal
        row1.spacing = 6
        row1.alignment = .centerY

        let row2 = NSStackView(views: [dirLabel, directoryField, browseButton, subfoldersCheck])
        row2.orientation = .horizontal
        row2.spacing = 6
        row2.alignment = .centerY

        let row3 = NSStackView(views: [caseCheck, wholeWordCheck, regexCheck, spinner, spacer, statusLabel])
        row3.orientation = .horizontal
        row3.spacing = 10
        row3.alignment = .centerY

        // Table
        let fileColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("file"))
        fileColumn.title = L10n.t("File")
        fileColumn.width = 260
        fileColumn.minWidth = 140
        let lineColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("line"))
        lineColumn.title = L10n.t("Line")
        lineColumn.width = 56
        lineColumn.minWidth = 44
        let textColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("text"))
        textColumn.title = L10n.t("Line Text")
        textColumn.width = 520
        textColumn.minWidth = 200
        localization.add { [weak fileColumn] in fileColumn?.title = L10n.t("File") }
        localization.add { [weak lineColumn] in lineColumn?.title = L10n.t("Line") }
        localization.add { [weak textColumn] in textColumn?.title = L10n.t("Line Text") }
        tableView.addTableColumn(fileColumn)
        tableView.addTableColumn(lineColumn)
        tableView.addTableColumn(textColumn)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.usesAlternatingRowBackgroundColors = true
        tableView.rowHeight = 18
        tableView.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        tableView.target = self
        tableView.doubleAction = #selector(openSelectedHit(_:))
        tableView.allowsMultipleSelection = false

        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .bezelBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView(views: [row1, row2, row3, scrollView])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            row1.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -24),
            row2.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -24),
            row3.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -24),
            scrollView.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -24),
            scrollView.heightAnchor.constraint(greaterThanOrEqualToConstant: 200)
        ])

        // Defaults
        let savedDir = UserDefaults.standard.string(forKey: "findInFilesDirectory")
        if let savedDir, FileManager.default.fileExists(atPath: savedDir) {
            directoryField.stringValue = savedDir
        } else if let docURL = mainWindowController?.activeDocument?.url {
            directoryField.stringValue = docURL.deletingLastPathComponent().path
        } else {
            directoryField.stringValue = NSHomeDirectory()
        }
    }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        if let text = NSPasteboard.general.string(forType: .string), text.isSingleLine, text.count < 200, searchField.stringValue.isEmpty {
            searchField.stringValue = text
        }
        window?.makeFirstResponder(searchField)
        searchField.selectText(nil)
    }

    // MARK: - Actions

    @objc private func browseDirectory(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.prompt = L10n.t("Choose")
        if !directoryField.stringValue.isEmpty {
            panel.directoryURL = URL(fileURLWithPath: directoryField.stringValue, isDirectory: true)
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        directoryField.stringValue = url.path
        UserDefaults.standard.set(url.path, forKey: "findInFilesDirectory")
    }

    @objc private func startSearch(_ sender: Any?) {
        let query = searchField.stringValue
        guard !query.isEmpty else { NSSound.beep(); return }
        let directory = directoryField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory, isDirectory: &isDirectory), isDirectory.boolValue else {
            statusState = .directoryNotFound
            refreshStatusLabel()
            NSSound.beep()
            return
        }
        UserDefaults.standard.set(directory, forKey: "findInFilesDirectory")

        let options = SearchOptions(caseSensitive: caseCheck.state == .on,
                                    wholeWord: wholeWordCheck.state == .on,
                                    regex: regexCheck.state == .on,
                                    inSelection: false,
                                    wrap: false)
        if options.regex, SearchEngine.regex(for: query, options: options) == nil {
            statusState = .invalidRegex
            refreshStatusLabel()
            NSSound.beep()
            return
        }
        let subfolders = subfoldersCheck.state == .on
        let token = UUID()
        searchToken = token
        hits = []
        tableView.reloadData()
        statusState = .searching
        refreshStatusLabel()
        spinner.startAnimation(nil)
        searchButton.isEnabled = false

        DispatchQueue.global(qos: .userInitiated).async {
            let outcome = FindInFilesWindowController.performSearch(query: query, directory: directory,
                                                                    options: options, subfolders: subfolders)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.searchToken == token else { return }
                self.spinner.stopAnimation(nil)
                self.searchButton.isEnabled = true
                self.hits = outcome.hits
                self.tableView.reloadData()
                self.statusState = .results(outcome)
                self.refreshStatusLabel()
            }
        }
    }

    /// Renders the current search status in the active interface language.
    private func refreshStatusLabel() {
        switch statusState {
        case .idle:
            statusLabel.stringValue = ""
        case .searching:
            statusLabel.stringValue = L10n.t("Searching…")
        case .directoryNotFound:
            statusLabel.stringValue = L10n.t("Directory not found.")
        case .invalidRegex:
            statusLabel.stringValue = L10n.t("Invalid regular expression.")
        case .results(let outcome):
            if outcome.hits.isEmpty {
                statusLabel.stringValue = L10n.f("No matches found. Scanned %d files.", outcome.filesScanned)
            } else {
                let seconds = String(format: "%.2f", outcome.duration)
                let truncated = outcome.truncated ? L10n.t(" (limit reached)") : ""
                let matches = L10n.f(outcome.hits.count == 1 ? "%d match" : "%d matches", outcome.hits.count)
                let files = L10n.f(outcome.filesWithHits == 1 ? "%d file" : "%d files", outcome.filesWithHits)
                statusLabel.stringValue = L10n.f("%@ in %@ — scanned %d files in %@s%@",
                                                 matches, files, outcome.filesScanned, seconds, truncated)
            }
        }
    }

    // MARK: - Search (background)

    struct Outcome {
        var hits: [Hit]
        var filesScanned: Int
        var filesWithHits: Int
        var truncated: Bool
        var duration: Double
    }

    private static let skippedDirectories: Set<String> = [
        ".git", ".svn", ".hg", "node_modules", ".build", "DerivedData", "Pods", "Carthage",
        ".idea", ".vscode", "__pycache__", ".venv", "venv", ".Trash", ".cache"
    ]

    static func performSearch(query: String, directory: String, options: SearchOptions, subfolders: Bool) -> Outcome {
        let start = Date()
        var hits: [Hit] = []
        var filesScanned = 0
        var filesWithHits = 0
        var truncated = false
        let maxHits = 5000
        let maxFileSize = 8_000_000
        let maxHitsPerFile = 500
        let fileManager = FileManager.default
        let rootURL = URL(fileURLWithPath: directory, isDirectory: true)

        var enumerationOptions: FileManager.DirectoryEnumerationOptions = [.skipsHiddenFiles]
        if !subfolders { enumerationOptions.insert(.skipsSubdirectoryDescendants) }
        guard let enumerator = fileManager.enumerator(at: rootURL,
                                                      includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .fileSizeKey],
                                                      options: enumerationOptions) else {
            return Outcome(hits: [], filesScanned: 0, filesWithHits: 0, truncated: false, duration: Date().timeIntervalSince(start))
        }

        outer: for case let url as URL in enumerator {
            if truncated { break }
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey, .fileSizeKey])
            if values?.isDirectory == true {
                if skippedDirectories.contains(url.lastPathComponent) {
                    enumerator.skipDescendants()
                }
                continue
            }
            guard values?.isRegularFile == true else { continue }
            let size = values?.fileSize ?? 0
            if size == 0 || size > maxFileSize { continue }
            guard let data = try? Data(contentsOf: url), !EncodingSupport.looksBinary(data) else { continue }
            filesScanned += 1
            let text: String
            if let utf8 = String(data: data, encoding: .utf8) {
                text = utf8
            } else if let cp1252 = String(data: data, encoding: .windowsCP1252) {
                text = cp1252
            } else {
                text = String(decoding: data, as: UTF8.self)
            }
            let matches = SearchEngine.findAll(in: text, query: query, options: options)
            if matches.isEmpty { continue }
            filesWithHits += 1
            let ns = text as NSString
            let starts = computeLineStarts(ns)
            var perFile = 0
            for match in matches {
                if hits.count >= maxHits {
                    truncated = true
                    break outer
                }
                if perFile >= maxHitsPerFile {
                    truncated = true
                    break
                }
                perFile += 1
                let line = lineNumber(for: match.location, lineStarts: starts)
                let lineStart = starts[line - 1]
                let lineRange = ns.lineRange(for: NSRange(location: lineStart, length: 0))
                var lineText = ns.substring(with: lineRange)
                while lineText.hasSuffix("\n") || lineText.hasSuffix("\r") { lineText.removeLast() }
                lineText = lineText.replacingOccurrences(of: "\t", with: " ")
                if lineText.count > 400 { lineText = String(lineText.prefix(400)) + "…" }
                hits.append(Hit(url: url, line: line, column: match.location - lineStart,
                                matchLength: match.length, lineText: lineText))
            }
        }

        hits.sort { a, b in
            if a.url.path != b.url.path { return a.url.path.localizedCaseInsensitiveCompare(b.url.path) == .orderedAscending }
            if a.line != b.line { return a.line < b.line }
            return a.column < b.column
        }
        return Outcome(hits: hits, filesScanned: filesScanned, filesWithHits: filesWithHits,
                       truncated: truncated, duration: Date().timeIntervalSince(start))
    }

    // MARK: - Table

    func numberOfRows(in tableView: NSTableView) -> Int {
        hits.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard hits.indices.contains(row), let columnID = tableColumn?.identifier.rawValue else { return nil }
        let hit = hits[row]
        let identifier = NSUserInterfaceItemIdentifier("cell-" + columnID)
        let field: NSTextField
        if let reused = tableView.makeView(withIdentifier: identifier, owner: self) as? NSTextField {
            field = reused
        } else {
            field = NSTextField(labelWithString: "")
            field.identifier = identifier
            field.font = NSFont(name: "Menlo", size: 11) ?? .monospacedSystemFont(ofSize: 11, weight: .regular)
            field.lineBreakMode = .byTruncatingTail
            field.isSelectable = false
        }
        switch columnID {
        case "file":
            field.stringValue = hit.url.path
            field.textColor = .labelColor
        case "line":
            field.stringValue = String(hit.line)
            field.textColor = .secondaryLabelColor
        default:
            field.stringValue = hit.lineText.trimmingCharacters(in: .whitespaces)
            field.textColor = .labelColor
        }
        return field
    }

    private func openHit(_ hit: Hit) {
        guard let main = mainWindowController else { return }
        main.open(urls: [hit.url])
        guard let editor = main.editors.first(where: { $0.document.url?.standardizedFileURL == hit.url.standardizedFileURL }) else { return }
        if editor.document.isHexMode { editor.setHexMode(false) }
        editor.goToLine(hit.line)
        let starts = editor.lineStarts
        if starts.indices.contains(hit.line - 1) {
            let start = starts[hit.line - 1] + hit.column
            let length = hit.matchLength
            if start >= 0, start + length <= editor.textView.textLength {
                let range = NSRange(location: start, length: length)
                editor.textView.setSelectedRange(range)
                editor.textView.showFindIndicator(for: range)
                editor.textView.scrollRangeToVisible(range)
            }
        }
        mainWindowController?.window?.makeKeyAndOrderFront(nil)
    }

    @objc private func openSelectedHit(_ sender: Any?) {
        let row = tableView.clickedRow >= 0 ? tableView.clickedRow : tableView.selectedRow
        guard hits.indices.contains(row) else { return }
        openHit(hits[row])
    }
}
