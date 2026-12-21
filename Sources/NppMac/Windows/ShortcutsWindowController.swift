import AppKit

struct ShortcutItem: Equatable {
    let shortcut: String
    let action: String
}

struct ShortcutSection: Equatable {
    let title: String
    let items: [ShortcutItem]
}

enum ShortcutRow: Equatable {
    case section(String)
    case item(ShortcutItem)
}

/// Single source of truth for the Help > Keyboard Shortcuts reference table.
enum ShortcutsCatalog {

    /// Localized view of the catalog for the current interface language.
    static var sections: [ShortcutSection] {
        baseSections.map { section in
            ShortcutSection(title: L10n.t(section.title),
                            items: section.items.map {
                                ShortcutItem(shortcut: $0.shortcut, action: L10n.t($0.action))
                            })
        }
    }

    static var rows: [ShortcutRow] {
        sections.flatMap { section in
            [ShortcutRow.section(section.title)] + section.items.map(ShortcutRow.item)
        }
    }

    /// English source catalog (also used as localization keys).
    private static let baseSections: [ShortcutSection] = [
        ShortcutSection(title: "File", items: [
            ShortcutItem(shortcut: "⌘N", action: "New"),
            ShortcutItem(shortcut: "⌘O", action: "Open…"),
            ShortcutItem(shortcut: "⌘W", action: "Close Tab"),
            ShortcutItem(shortcut: "⇧⌘W", action: "Close All Tabs"),
            ShortcutItem(shortcut: "⌘S", action: "Save"),
            ShortcutItem(shortcut: "⇧⌘S", action: "Save As…"),
            ShortcutItem(shortcut: "⌥⌘S", action: "Save All"),
            ShortcutItem(shortcut: "⌘R", action: "Reload from Disk"),
            ShortcutItem(shortcut: "⌘P", action: "Print…")
        ]),
        ShortcutSection(title: "Edit", items: [
            ShortcutItem(shortcut: "⌘Z", action: "Undo"),
            ShortcutItem(shortcut: "⇧⌘Z", action: "Redo"),
            ShortcutItem(shortcut: "⌘X", action: "Cut"),
            ShortcutItem(shortcut: "⌘C", action: "Copy"),
            ShortcutItem(shortcut: "⌘V", action: "Paste"),
            ShortcutItem(shortcut: "⌘A", action: "Select All"),
            ShortcutItem(shortcut: "⌘D", action: "Duplicate Line"),
            ShortcutItem(shortcut: "⇧⌘K", action: "Delete Line"),
            ShortcutItem(shortcut: "⌥⌘↑", action: "Move Line Up"),
            ShortcutItem(shortcut: "⌥⌘↓", action: "Move Line Down"),
            ShortcutItem(shortcut: "⌘]", action: "Indent"),
            ShortcutItem(shortcut: "⌘[", action: "Outdent"),
            ShortcutItem(shortcut: "⌘/", action: "Toggle Comment"),
            ShortcutItem(shortcut: "⌃⇧F", action: "Format Source Code"),
            ShortcutItem(shortcut: "⇧⌘U", action: "Uppercase"),
            ShortcutItem(shortcut: "⌘U", action: "Lowercase"),
            ShortcutItem(shortcut: "⌘J", action: "Join Lines"),
            ShortcutItem(shortcut: "⌃Space", action: "Word Completion")
        ]),
        ShortcutSection(title: "Search", items: [
            ShortcutItem(shortcut: "⌘F", action: "Find…"),
            ShortcutItem(shortcut: "⌘G", action: "Find Next"),
            ShortcutItem(shortcut: "⇧⌘G", action: "Find Previous"),
            ShortcutItem(shortcut: "⌥⌘F", action: "Replace…"),
            ShortcutItem(shortcut: "⇧⌘F", action: "Find in Files…"),
            ShortcutItem(shortcut: "⌘L", action: "Go to Line…"),
            ShortcutItem(shortcut: "⌘B", action: "Go to Matching Brace"),
            ShortcutItem(shortcut: "⌘F2", action: "Toggle Bookmark"),
            ShortcutItem(shortcut: "F2", action: "Next Bookmark"),
            ShortcutItem(shortcut: "⇧F2", action: "Previous Bookmark")
        ]),
        ShortcutSection(title: "View", items: [
            ShortcutItem(shortcut: "⌘=", action: "Zoom In"),
            ShortcutItem(shortcut: "⌘−", action: "Zoom Out"),
            ShortcutItem(shortcut: "⌘0", action: "Reset Zoom"),
            ShortcutItem(shortcut: "⌥⌘W", action: "Word Wrap"),
            ShortcutItem(shortcut: "⇧⌘H / ⌥⌘H", action: "Toggle Hex View"),
            ShortcutItem(shortcut: "⌃⌘F", action: "Enter Full Screen")
        ]),
        ShortcutSection(title: "Macro", items: [
            ShortcutItem(shortcut: "⇧⌘R", action: "Start / Stop Recording"),
            ShortcutItem(shortcut: "⇧⌘P", action: "Play Current Macro")
        ]),
        ShortcutSection(title: "Window", items: [
            ShortcutItem(shortcut: "⌃Tab", action: "Next Tab"),
            ShortcutItem(shortcut: "⇧⌃Tab", action: "Previous Tab"),
            ShortcutItem(shortcut: "⌘M", action: "Minimize")
        ]),
        ShortcutSection(title: "Application", items: [
            ShortcutItem(shortcut: "⌘,", action: "Preferences…"),
            ShortcutItem(shortcut: "⌥⌘/", action: "Keyboard Shortcuts"),
            ShortcutItem(shortcut: "⌘Q", action: "Quit NppMac")
        ])
    ]
}

/// Native table window opened by Help > Keyboard Shortcuts (⌥⌘/).
final class ShortcutsWindowController: NSWindowController, NSTableViewDataSource, NSTableViewDelegate {

    static let shortcutColumnID = NSUserInterfaceItemIdentifier("shortcut")
    static let actionColumnID = NSUserInterfaceItemIdentifier("action")

    private static let sectionCellID = NSUserInterfaceItemIdentifier("ShortcutSectionCell")
    private static let shortcutCellID = NSUserInterfaceItemIdentifier("ShortcutKeyCell")
    private static let actionCellID = NSUserInterfaceItemIdentifier("ShortcutActionCell")

    let tableView = NSTableView()
    private var rows: [ShortcutRow] { ShortcutsCatalog.rows }
    private let localization = LocalizationBag()
    private var appliedLanguage = Prefs.language

    init() {
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 640),
                           styleMask: [.titled, .closable, .resizable],
                           backing: .buffered, defer: false)
        win.title = L10n.t("Keyboard Shortcuts")
        win.minSize = NSSize(width: 520, height: 360)
        win.isReleasedWhenClosed = false
        super.init(window: win)
        setupUI()
        win.center()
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

    /// Relocalizes the window chrome and reloads the shortcut rows in place.
    func applyLanguage() {
        window?.title = L10n.t("Keyboard Shortcuts")
        localization.refresh()
        tableView.reloadData()
    }

    /// ⌘W closes this window when it is the key window.
    @objc func closeCurrentTab(_ sender: Any?) {
        window?.performClose(sender)
    }

    @objc private func closeWindow(_ sender: Any?) {
        window?.performClose(sender)
    }

    // MARK: - UI

    private func setupUI() {
        guard let content = window?.contentView else { return }

        let shortcutColumn = NSTableColumn(identifier: Self.shortcutColumnID)
        shortcutColumn.title = L10n.t("Shortcut")
        shortcutColumn.width = 190
        shortcutColumn.minWidth = 150
        shortcutColumn.maxWidth = 260
        shortcutColumn.resizingMask = [.userResizingMask]

        let actionColumn = NSTableColumn(identifier: Self.actionColumnID)
        actionColumn.title = L10n.t("Action")
        actionColumn.width = 460
        actionColumn.minWidth = 220
        actionColumn.resizingMask = [.autoresizingMask, .userResizingMask]

        tableView.addTableColumn(shortcutColumn)
        tableView.addTableColumn(actionColumn)
        tableView.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        tableView.style = .inset
        tableView.headerView = NSTableHeaderView(frame: NSRect(x: 0, y: 0, width: 640, height: 26))
        tableView.rowHeight = 26
        tableView.intercellSpacing = NSSize(width: 8, height: 0)
        tableView.allowsColumnReordering = false
        tableView.allowsMultipleSelection = false
        tableView.allowsEmptySelection = true
        tableView.usesAlternatingRowBackgroundColors = false
        tableView.selectionHighlightStyle = .regular
        tableView.backgroundColor = .clear
        tableView.dataSource = self
        tableView.delegate = self
        tableView.setAccessibilityLabel(L10n.t("Keyboard Shortcuts"))

        localization.add { [weak shortcutColumn] in shortcutColumn?.title = L10n.t("Shortcut") }
        localization.add { [weak actionColumn] in actionColumn?.title = L10n.t("Action") }

        let scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false

        let hint = NSTextField(labelWithString: L10n.t("Open this list anytime with ⌥⌘/."))
        hint.translatesAutoresizingMaskIntoConstraints = false
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .secondaryLabelColor
        localization.add { [weak hint] in hint?.stringValue = L10n.t("Open this list anytime with ⌥⌘/.") }

        let closeButton = NSButton(title: L10n.t("Close"), target: self, action: #selector(closeWindow(_:)))
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        closeButton.bezelStyle = .rounded
        closeButton.keyEquivalent = "\u{1b}"
        localization.add { [weak closeButton] in closeButton?.title = L10n.t("Close") }
        localization.add { [weak self] in self?.tableView.setAccessibilityLabel(L10n.t("Keyboard Shortcuts")) }

        content.addSubview(scrollView)
        content.addSubview(hint)
        content.addSubview(closeButton)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: content.topAnchor, constant: 16),
            scrollView.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            scrollView.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            scrollView.bottomAnchor.constraint(equalTo: closeButton.topAnchor, constant: -12),

            closeButton.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            closeButton.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -16),

            hint.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 22),
            hint.centerYAnchor.constraint(equalTo: closeButton.centerYAnchor),
            hint.trailingAnchor.constraint(lessThanOrEqualTo: closeButton.leadingAnchor, constant: -12)
        ])
    }

    private func cell(identifier: NSUserInterfaceItemIdentifier, font: NSFont,
                      color: NSColor) -> NSTableCellView {
        if let reused = tableView.makeView(withIdentifier: identifier, owner: self) as? NSTableCellView {
            return reused
        }
        let cell = NSTableCellView()
        cell.identifier = identifier
        let field = NSTextField(labelWithString: "")
        field.translatesAutoresizingMaskIntoConstraints = false
        field.lineBreakMode = .byTruncatingTail
        field.maximumNumberOfLines = 1
        field.font = font
        field.textColor = color
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        cell.addSubview(field)
        cell.textField = field
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
            field.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
            field.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])
        return cell
    }

    // MARK: - NSTableViewDataSource

    func numberOfRows(in tableView: NSTableView) -> Int {
        rows.count
    }

    // MARK: - NSTableViewDelegate

    func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool {
        if case .section = rows[row] { return true }
        return false
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        if case .item = rows[row] { return true }
        return false
    }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        switch rows[row] {
        case .section: return 34
        case .item: return 26
        }
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        switch rows[row] {
        case .section(let title):
            let cell = cell(identifier: Self.sectionCellID,
                            font: .systemFont(ofSize: 11, weight: .semibold),
                            color: .secondaryLabelColor)
            cell.textField?.attributedStringValue = NSAttributedString(
                string: title.uppercased(),
                attributes: [
                    .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
                    .foregroundColor: NSColor.secondaryLabelColor,
                    .kern: 0.6
                ]
            )
            return cell

        case .item(let item):
            if tableColumn?.identifier == Self.shortcutColumnID {
                let cell = cell(identifier: Self.shortcutCellID,
                                font: .monospacedSystemFont(ofSize: 12.5, weight: .semibold),
                                color: .labelColor)
                cell.textField?.stringValue = item.shortcut
                return cell
            }
            let cell = cell(identifier: Self.actionCellID,
                            font: .systemFont(ofSize: 13),
                            color: .labelColor)
            cell.textField?.stringValue = item.action
            return cell
        }
    }
}
