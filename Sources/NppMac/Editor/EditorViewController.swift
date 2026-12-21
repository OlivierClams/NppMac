import AppKit

final class EditorViewController: NSViewController, NSTextViewDelegate, NSTextStorageDelegate,
                                 HexEditorDelegate, HexToolbarDelegate {

    let document: Document
    weak var windowController: MainWindowController?

    var textView: CodeTextView!
    var scrollView: NSScrollView!
    var ruler: LineNumberRulerView!
    var hexContainer: NSView!
    var hexToolbar: HexToolbarView!
    var hexScrollView: NSScrollView!
    var hexView: HexEditorView!

    var lineStarts: [Int] = [0]
    private var isProgrammatic = false
    private var isApplyingHighlight = false
    private var highlightWorkItem: DispatchWorkItem?
    private var lastCaretLine = -1

    init(document: Document) {
        self.document = document
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        highlightWorkItem?.cancel()
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - View construction

    override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 900, height: 520))
        root.autoresizingMask = [.width, .height]
        view = root

        let storage = NSTextStorage()
        let layoutManager = CodeLayoutManager()
        storage.addLayoutManager(layoutManager)
        let container = NSTextContainer(size: NSSize(width: 900, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layoutManager.addTextContainer(container)

        let tv = CodeTextView(frame: NSRect(x: 0, y: 0, width: 900, height: 520), textContainer: container)
        tv.editor = self
        tv.autoresizingMask = [.width]
        tv.minSize = NSSize(width: 0, height: 0)
        tv.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.textContainerInset = NSSize(width: 6, height: 8)
        tv.allowsUndo = true
        tv.usesFindBar = false
        tv.isRichText = false
        tv.importsGraphics = false
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticTextReplacementEnabled = false
        tv.isAutomaticSpellingCorrectionEnabled = false
        tv.isContinuousSpellCheckingEnabled = false
        tv.isGrammarCheckingEnabled = false
        tv.isAutomaticLinkDetectionEnabled = false
        tv.smartInsertDeleteEnabled = false
        tv.usesFontPanel = false
        tv.isIncrementalSearchingEnabled = false
        tv.delegate = self
        tv.registerForDraggedTypes([.fileURL, .string])
        storage.delegate = self

        let sv = NSScrollView(frame: root.bounds)
        sv.autoresizingMask = [.width, .height]
        sv.hasVerticalScroller = true
        sv.hasHorizontalScroller = false
        sv.autohidesScrollers = true
        sv.borderType = .noBorder
        sv.drawsBackground = true
        sv.documentView = tv
        sv.hasVerticalRuler = true
        sv.rulersVisible = true

        let ruler = LineNumberRulerView(scrollView: sv, editor: self)
        sv.verticalRulerView = ruler

        // Hex container
        let hexRoot = NSView(frame: root.bounds)
        hexRoot.autoresizingMask = [.width, .height]
        hexRoot.isHidden = true

        let toolbar = HexToolbarView()
        toolbar.delegate = self
        hexRoot.addSubview(toolbar)

        let hsv = NSScrollView(frame: .zero)
        hsv.translatesAutoresizingMaskIntoConstraints = false
        hsv.hasVerticalScroller = true
        hsv.hasHorizontalScroller = true
        hsv.autohidesScrollers = false
        hsv.borderType = .noBorder
        hsv.drawsBackground = true
        hsv.backgroundColor = Theme.background
        hexRoot.addSubview(hsv)

        NSLayoutConstraint.activate([
            toolbar.leadingAnchor.constraint(equalTo: hexRoot.leadingAnchor),
            toolbar.trailingAnchor.constraint(equalTo: hexRoot.trailingAnchor),
            toolbar.topAnchor.constraint(equalTo: hexRoot.topAnchor),
            hsv.leadingAnchor.constraint(equalTo: hexRoot.leadingAnchor),
            hsv.trailingAnchor.constraint(equalTo: hexRoot.trailingAnchor),
            hsv.topAnchor.constraint(equalTo: toolbar.bottomAnchor),
            hsv.bottomAnchor.constraint(equalTo: hexRoot.bottomAnchor)
        ])

        let hv = HexEditorView()
        hv.delegate = self
        hv.documentUndoManager = document.undoManager
        hsv.documentView = hv

        root.addSubview(sv)
        root.addSubview(hexRoot)

        self.textView = tv
        self.scrollView = sv
        self.ruler = ruler
        self.hexContainer = hexRoot
        self.hexToolbar = toolbar
        self.hexScrollView = hsv
        self.hexView = hv

        hsv.contentView.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(hexClipFrameChanged),
                                               name: NSView.frameDidChangeNotification, object: hsv.contentView)

        loadDocumentIntoView()
        applyPreferences()
    }

    @objc private func hexClipFrameChanged() {
        guard document.isHexMode else { return }
        hexView.fitInScrollView()
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        if document.isHexMode {
            hexView.fitInScrollView()
        }
    }

    // MARK: - Loading and preferences

    private func loadDocumentIntoView() {
        isProgrammatic = true
        textView.string = document.text
        textView.setSelectedRange(NSRange(location: 0, length: 0))
        isProgrammatic = false
        lineStarts = computeLineStarts(textView.string as NSString)
        document.undoManager.removeAllActions()
        restoreCursorState()
        updateRulerWidth()
        highlightNow()
    }

    /// Reloads the text view from `document.text` (used after hex mode, reload, encoding change).
    func reloadTextFromDocument() {
        isProgrammatic = true
        textView.string = document.text
        isProgrammatic = false
        lineStarts = computeLineStarts(textView.string as NSString)
        document.undoManager.removeAllActions()
        let caret = clamp(document.cursorLocation, 0, textView.textLength)
        textView.setSelectedRange(NSRange(location: caret, length: clamp(document.cursorLength, 0, textView.textLength - caret)))
        updateRulerWidth()
        highlightNow()
        updateTypingAttributes()
        textView.needsDisplay = true
        ruler.needsDisplay = true
    }

    func applyPreferences() {
        let font = Prefs.editorFont
        textView.font = font
        textView.textColor = Theme.text
        textView.backgroundColor = Theme.background
        textView.insertionPointColor = Theme.accent
        textView.selectedTextAttributes = [.backgroundColor: Theme.selection]
        scrollView.backgroundColor = Theme.background
        scrollView.rulersVisible = Prefs.showLineNumbers
        hexScrollView.backgroundColor = Theme.background
        applyHexBytesPerRow()
        applyWordWrap()
        updateRulerWidth()
        highlightNow()
        updateTypingAttributes()
        textView.needsDisplay = true
        ruler.needsDisplay = true
        hexView.needsDisplay = true
    }

    /// Re-applies localized labels in the hex toolbar after the interface language changed.
    func applyLocalization() {
        hexToolbar.applyLocalization()
        hexView.needsDisplay = true
    }

    private func applyHexBytesPerRow() {
        let value = Prefs.hexBytesPerRow
        hexToolbar.setBytesPerRow(value)
        if hexView.bytesPerRow != value {
            hexView.bytesPerRow = value
        }
    }

    func applyWordWrap() {
        guard let container = textView.textContainer else { return }
        let wrap = Prefs.wordWrap
        if wrap {
            scrollView.hasHorizontalScroller = false
            container.widthTracksTextView = true
            container.containerSize = NSSize(width: max(1, scrollView.contentSize.width), height: CGFloat.greatestFiniteMagnitude)
            textView.isHorizontallyResizable = false
            textView.autoresizingMask = [.width]
            textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            textView.frame.size.width = max(1, scrollView.contentSize.width)
        } else {
            scrollView.hasHorizontalScroller = true
            container.widthTracksTextView = false
            container.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            textView.isHorizontallyResizable = true
            textView.autoresizingMask = []
            textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            textView.sizeToFit()
        }
    }

    private func paragraphStyle(for font: NSFont) -> NSParagraphStyle {
        let paragraph = NSMutableParagraphStyle()
        let spaceWidth = (" " as NSString).size(withAttributes: [.font: font]).width
        paragraph.defaultTabInterval = max(1, spaceWidth * CGFloat(Prefs.tabWidth))
        paragraph.tabStops = []
        paragraph.lineBreakMode = .byWordWrapping
        return paragraph
    }

    func updateTypingAttributes() {
        guard !textView.hasMarkedText() else { return }
        let font = Prefs.editorFont
        textView.typingAttributes = [
            .font: font,
            .foregroundColor: Theme.text,
            .paragraphStyle: paragraphStyle(for: font)
        ]
    }

    func updateRulerWidth() {
        let digits = max(3, String(max(1, lineStarts.count)).count)
        let font = NSFont.monospacedDigitSystemFont(ofSize: max(9, Prefs.fontSize - 2), weight: .regular)
        let digitWidth = ("0" as NSString).size(withAttributes: [.font: font]).width
        let thickness = ceil(digitWidth * CGFloat(digits)) + 28
        if abs(ruler.ruleThickness - thickness) > 0.5 {
            ruler.ruleThickness = thickness
        }
        ruler.needsDisplay = true
    }

    // MARK: - Cursor state

    var currentLineIndex: Int {
        let location = min(textView.selectedRange().location, textView.textLength)
        return max(0, lineNumber(for: location, lineStarts: lineStarts) - 1)
    }

    func saveCursorState() {
        guard isViewLoaded else { return }
        let range = textView.selectedRange()
        document.cursorLocation = range.location
        document.cursorLength = range.length
        document.scrollOrigin = scrollView.contentView.bounds.origin
    }

    func restoreCursorState() {
        let length = textView.textLength
        let location = clamp(document.cursorLocation, 0, length)
        let selLength = clamp(document.cursorLength, 0, length - location)
        textView.setSelectedRange(NSRange(location: location, length: selLength))
        if document.scrollOrigin != .zero {
            textView.scroll(NSPoint(x: 0, y: document.scrollOrigin.y))
        } else {
            textView.scrollRangeToVisible(NSRange(location: location, length: selLength))
        }
    }

    // MARK: - Undo

    func undoManager(for view: NSTextView) -> UndoManager? {
        document.undoManager
    }

    // MARK: - Text change handling

    func textDidChange(_ notification: Notification) {
        guard !isProgrammatic, !isApplyingHighlight else { return }
        guard !document.isHexMode else { return }
        document.noteTextEdited(textView.string)
        lineStarts = computeLineStarts(textView.string as NSString)
        updateRulerWidth()
        clearFindHighlights()
        windowController?.documentDidChange(self)
        scheduleHighlight()
        updateTypingAttributes()
        ruler.needsDisplay = true
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        guard !isProgrammatic else { return }
        let line = currentLineIndex
        if line != lastCaretLine {
            lastCaretLine = line
            textView.needsDisplay = true
            ruler.needsDisplay = true
        }
        if !document.isHexMode {
            document.cursorLocation = textView.selectedRange().location
            document.cursorLength = textView.selectedRange().length
        }
        updateTypingAttributes()
        windowController?.statusDidChange()
    }

    func textStorage(_ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
                     range editedRange: NSRange, changeInLength delta: Int) {
        guard editedMask.contains(.editedCharacters), !isProgrammatic, !isApplyingHighlight else { return }
        guard !document.isHexMode else { return }
        MacroManager.shared.recordEdit(textStorage: textStorage, range: editedRange,
                                       changeInLength: delta, document: document)
    }

    // MARK: - Highlighting

    func scheduleHighlight() {
        highlightWorkItem?.cancel()
        guard !document.isHexMode else { return }
        let item = DispatchWorkItem { [weak self] in
            self?.highlightNow()
        }
        highlightWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.07, execute: item)
    }

    func highlightNow() {
        guard isViewLoaded, !document.isHexMode, let storage = textView.textStorage else { return }
        let font = Prefs.editorFont
        if storage.length > 1_500_000 {
            // Too large for full highlighting: keep plain styling.
            let full = NSRange(location: 0, length: storage.length)
            isApplyingHighlight = true
            storage.beginEditing()
            storage.addAttributes([.font: font, .foregroundColor: Theme.text], range: full)
            storage.endEditing()
            isApplyingHighlight = false
            updateTypingAttributes()
            return
        }
        isApplyingHighlight = true
        SyntaxHighlighter.highlight(textStorage: storage, language: document.language, font: font)
        isApplyingHighlight = false
        updateTypingAttributes()
        ruler.needsDisplay = true
    }

    // MARK: - Word completion

    func completions(forPartialWordRange charRange: NSRange) -> [String] {
        let ns = textView.string as NSString
        guard charRange.upperBound <= ns.length else { return [] }
        let partial = ns.substring(with: charRange).lowercased()
        guard !partial.isEmpty, partial.count < 60 else { return [] }
        var seen = Set<String>()
        var result: [String] = []
        guard let regex = try? NSRegularExpression(pattern: "[A-Za-z_][A-Za-z0-9_]*", options: []) else { return [] }
        let limit = NSRange(location: 0, length: min(ns.length, 1_500_000))
        regex.enumerateMatches(in: ns as String, options: [], range: limit) { match, _, stop in
            guard let range = match?.range else { return }
            let word = ns.substring(with: range)
            if word.count > partial.count, word.lowercased().hasPrefix(partial), !seen.contains(word) {
                seen.insert(word)
                result.append(word)
                if result.count >= 400 { stop.pointee = true }
            }
        }
        return result.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    // MARK: - Files dropped on the editor

    func openFiles(_ urls: [URL]) {
        windowController?.open(urls: urls)
    }

    // MARK: - Hex mode

    func toggleHexMode() {
        setHexMode(!document.isHexMode)
    }

    func setHexMode(_ enabled: Bool) {
        guard isViewLoaded, enabled != document.isHexMode else { return }
        if enabled {
            saveCursorState()
            document.enterHexMode()
            hexView.baselineData = document.originalData
            applyHexBytesPerRow()
            hexView.setData(document.hexData ?? Data())
            scrollView.isHidden = true
            hexContainer.isHidden = false
            hexView.fitInScrollView()
            view.window?.makeFirstResponder(hexView)
        } else {
            document.leaveHexMode()
            hexContainer.isHidden = true
            scrollView.isHidden = false
            reloadTextFromDocument()
            view.window?.makeFirstResponder(textView)
        }
        windowController?.documentDidChange(self)
        windowController?.statusDidChange()
    }

    func focusHexFind() {
        guard document.isHexMode else { return }
        hexToolbar.focusFindField()
    }

    func focusHexOffset() {
        guard document.isHexMode else { return }
        hexToolbar.focusOffsetField()
    }

    // HexEditorDelegate
    func hexEditorDidChangeData(_ editor: HexEditorView) {
        document.hexDataDidChange(editor.data)
        editor.baselineData = document.originalData
        editor.needsDisplay = true
        windowController?.documentDidChange(self)
        windowController?.statusDidChange()
    }

    func hexEditorSelectionDidChange(_ editor: HexEditorView) {
        windowController?.statusDidChange()
    }

    func hexEditorLayoutDidChange(_ editor: HexEditorView) {
        windowController?.statusDidChange()
    }

    // HexToolbarDelegate
    func hexToolbarGoToOffset(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            .replacingOccurrences(of: "0x", with: "")
        if let value = Int(trimmed, radix: 16) {
            hexView.goToOffset(value)
        } else {
            NSSound.beep()
        }
    }

    func hexToolbarFind(_ query: String, asHex: Bool, forward: Bool) {
        guard !query.isEmpty else {
            hexToolbar.focusFindField()
            return
        }
        if !hexView.find(query, asHex: asHex, forward: forward) {
            NSSound.beep()
        }
    }

    func hexToolbarDidSelectBytesPerRow(_ bytesPerRow: Int) {
        Prefs.hexBytesPerRow = bytesPerRow
        applyHexBytesPerRow()
    }

    func hexToolbarCloseHexMode() {
        setHexMode(false)
    }
}
