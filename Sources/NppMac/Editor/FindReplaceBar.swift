import AppKit

struct SearchOptions {
    var caseSensitive = false
    var wholeWord = false
    var regex = false
    var inSelection = false
    var wrap = true
}

enum SearchEngine {

    static func isWordUnit(_ c: unichar) -> Bool {
        (c >= 48 && c <= 57) || (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 95
    }

    static func regex(for query: String, options: SearchOptions) -> NSRegularExpression? {
        let pattern = options.wholeWord ? "\\b(?:\(query))\\b" : query
        let flags: NSRegularExpression.Options = options.caseSensitive ? [] : [.caseInsensitive]
        return try? NSRegularExpression(pattern: pattern, options: flags)
    }

    static func findAll(in text: String, query: String, options: SearchOptions, range: NSRange? = nil) -> [NSRange] {
        guard !query.isEmpty else { return [] }
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)
        let searchRange = (range ?? full).clamped(to: ns.length)
        guard searchRange.length > 0 else { return [] }
        var results: [NSRange] = []

        if options.regex {
            guard let regex = regex(for: query, options: options) else { return [] }
            regex.enumerateMatches(in: text, options: [], range: searchRange) { match, _, _ in
                if let r = match?.range, r.length > 0 {
                    results.append(r)
                }
            }
            return results
        }

        let compareOptions: NSString.CompareOptions = options.caseSensitive ? [] : [.caseInsensitive]
        let queryLength = (query as NSString).length
        var location = searchRange.location
        let limit = searchRange.upperBound
        while location < limit {
            let remaining = NSRange(location: location, length: limit - location)
            let found = ns.range(of: query, options: compareOptions, range: remaining)
            if found.location == NSNotFound { break }
            var accept = true
            if options.wholeWord {
                if found.location > 0, isWordUnit(ns.character(at: found.location - 1)) { accept = false }
                if found.upperBound < ns.length, isWordUnit(ns.character(at: found.upperBound)) { accept = false }
            }
            if accept {
                results.append(found)
                location = found.upperBound
            } else {
                location = found.location + max(1, min(queryLength, 1))
            }
        }
        return results
    }

    static func expandReplacement(in text: String, range: NSRange, query: String, replacement: String, options: SearchOptions) -> String {
        guard options.regex, let regex = regex(for: query, options: options),
              let match = regex.firstMatch(in: text, options: [], range: range) else {
            return replacement
        }
        return regex.replacementString(for: match, in: text, offset: 0, template: replacement)
    }
}

protocol FindReplaceDelegate: AnyObject {
    func findBar(_ bar: FindReplaceBar, findNext forward: Bool)
    func findBarReplaceOne(_ bar: FindReplaceBar)
    func findBarReplaceAll(_ bar: FindReplaceBar)
    func findBarOptionsChanged(_ bar: FindReplaceBar)
    func findBarDidClose(_ bar: FindReplaceBar)
}

final class FindReplaceBar: NSView, NSSearchFieldDelegate {

    weak var delegate: FindReplaceDelegate?

    let searchField = NSSearchField()
    let replaceField = NSTextField()
    let caseCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    let wholeWordCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    let regexCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    let selectionCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    let wrapCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    let statusLabel = NSTextField(labelWithString: "")
    private let localization = LocalizationBag()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        setup()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
        NSColor.separatorColor.setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
        NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill()
    }

    private func setup() {
        let findLabel = NSTextField(labelWithString: "")
        findLabel.font = .systemFont(ofSize: 12)
        findLabel.alignment = .right
        findLabel.widthAnchor.constraint(equalToConstant: 56).isActive = true
        localization.add { [weak findLabel] in findLabel?.stringValue = L10n.t("Find:") }

        searchField.placeholderString = L10n.t("Find in document")
        localization.add { [weak searchField] in searchField?.placeholderString = L10n.t("Find in document") }
        searchField.controlSize = .regular
        searchField.delegate = self
        searchField.target = self
        searchField.action = #selector(searchAction)
        searchField.sendsSearchStringImmediately = false
        searchField.sendsWholeSearchString = true
        searchField.widthAnchor.constraint(greaterThanOrEqualToConstant: 220).isActive = true

        let nextButton = NSButton(title: L10n.t("Find Next"), target: self, action: #selector(findNextAction))
        let prevButton = NSButton(title: L10n.t("Find Previous"), target: self, action: #selector(findPrevAction))
        nextButton.bezelStyle = .rounded
        prevButton.bezelStyle = .rounded
        nextButton.keyEquivalent = "\r"
        localization.add { [weak nextButton] in nextButton?.title = L10n.t("Find Next") }
        localization.add { [weak prevButton] in prevButton?.title = L10n.t("Find Previous") }

        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingTail

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let doneButton = NSButton(title: L10n.t("Done"), target: self, action: #selector(closeAction))
        doneButton.bezelStyle = .rounded
        doneButton.keyEquivalent = "\u{1b}"
        localization.add { [weak doneButton] in doneButton?.title = L10n.t("Done") }

        let row1 = NSStackView(views: [findLabel, searchField, nextButton, prevButton, statusLabel, spacer, doneButton])
        row1.orientation = .horizontal
        row1.alignment = .centerY
        row1.spacing = 6

        let replaceLabel = NSTextField(labelWithString: "")
        replaceLabel.font = .systemFont(ofSize: 12)
        replaceLabel.alignment = .right
        replaceLabel.widthAnchor.constraint(equalToConstant: 56).isActive = true
        localization.add { [weak replaceLabel] in replaceLabel?.stringValue = L10n.t("Replace:") }

        replaceField.placeholderString = L10n.t("Replacement text")
        localization.add { [weak replaceField] in replaceField?.placeholderString = L10n.t("Replacement text") }
        replaceField.delegate = self
        replaceField.target = self
        replaceField.action = #selector(replaceAction)
        replaceField.widthAnchor.constraint(greaterThanOrEqualToConstant: 220).isActive = true

        let replaceButton = NSButton(title: L10n.t("Replace"), target: self, action: #selector(replaceAction))
        replaceButton.bezelStyle = .rounded
        let replaceAllButton = NSButton(title: L10n.t("Replace All"), target: self, action: #selector(replaceAllAction))
        replaceAllButton.bezelStyle = .rounded
        localization.add { [weak replaceButton] in replaceButton?.title = L10n.t("Replace") }
        localization.add { [weak replaceAllButton] in replaceAllButton?.title = L10n.t("Replace All") }

        let checks: [(NSButton, String)] = [
            (caseCheck, "Match case"),
            (wholeWordCheck, "Whole word"),
            (regexCheck, "Regex"),
            (selectionCheck, "In selection"),
            (wrapCheck, "Wrap around")
        ]
        for (check, title) in checks {
            localization.add { [weak check] in check?.title = L10n.t(title) }
            check.controlSize = .small
            check.font = .systemFont(ofSize: 11)
            check.target = self
            check.action = #selector(optionsAction)
        }
        wrapCheck.state = .on

        let row2 = NSStackView(views: [replaceLabel, replaceField, replaceButton, replaceAllButton, caseCheck, wholeWordCheck, regexCheck, selectionCheck, wrapCheck])
        row2.orientation = .horizontal
        row2.alignment = .centerY
        row2.spacing = 8

        let stack = NSStackView(views: [row1, row2])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: 7, left: 10, bottom: 7, right: 10)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            row1.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -20),
            row2.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor, constant: -20),
            heightAnchor.constraint(equalToConstant: 72)
        ])
    }

    // MARK: - State

    var query: String { searchField.stringValue }
    var replacement: String { replaceField.stringValue }

    var options: SearchOptions {
        SearchOptions(caseSensitive: caseCheck.state == .on,
                      wholeWord: wholeWordCheck.state == .on,
                      regex: regexCheck.state == .on,
                      inSelection: selectionCheck.state == .on,
                      wrap: wrapCheck.state == .on)
    }

    func setQuery(_ text: String, replacement: String? = nil) {
        searchField.stringValue = text
        if let replacement { replaceField.stringValue = replacement }
    }

    func focusSearchField() {
        window?.makeFirstResponder(searchField)
        searchField.selectText(nil)
    }

    func focusReplaceField() {
        window?.makeFirstResponder(replaceField)
        replaceField.selectText(nil)
    }

    func setStatus(_ text: String) {
        statusLabel.stringValue = text
    }

    /// Re-applies localized labels and placeholders after the interface language changed.
    func applyLocalization() {
        localization.refresh()
    }

    // MARK: - Actions

    @objc private func searchAction() {
        guard !query.isEmpty else { return }
        delegate?.findBar(self, findNext: true)
    }

    @objc private func findNextAction() {
        guard !query.isEmpty else { return }
        delegate?.findBar(self, findNext: true)
    }

    @objc private func findPrevAction() {
        guard !query.isEmpty else { return }
        delegate?.findBar(self, findNext: false)
    }

    @objc private func replaceAction() {
        guard !query.isEmpty else { return }
        delegate?.findBarReplaceOne(self)
    }

    @objc private func replaceAllAction() {
        guard !query.isEmpty else { return }
        delegate?.findBarReplaceAll(self)
    }

    @objc private func optionsAction() {
        delegate?.findBarOptionsChanged(self)
    }

    @objc private func closeAction() {
        delegate?.findBarDidClose(self)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            delegate?.findBarDidClose(self)
            return true
        }
        return false
    }

    override func cancelOperation(_ sender: Any?) {
        delegate?.findBarDidClose(self)
    }
}
